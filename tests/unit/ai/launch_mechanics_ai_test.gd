extends "res://tests/framework/test_case.gd"
## RESET-18 AI scoring + deterministic default decision answers for the launch
## vocabulary. Uses only public PlayerView-shaped dictionaries.

const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const MechanicsScoringScript = preload("res://src/ai/mechanics_scoring.gd")


func _player(
	seat: int,
	faction: String,
	life: int,
	capacity: int,
	debt: int = 0,
	ward: int = 0,
	command: int = 0,
	leverage: int = 0
) -> Dictionary:
	var counters := {"debt": debt, "ward": ward, "command": command, "leverage": leverage}
	return {
		"seat": seat,
		"name": "P%d" % (seat + 1),
		"status": 0,
		"team": "",
		"primary_faction": faction,
		"secondary_faction": "",
		"life": life,
		"shield": 0,
		"debt": debt,
		"ward": ward,
		"command": command,
		"leverage": leverage,
		"counters": counters,
		"debt_projection": {"payment": mini(debt, capacity), "life_loss": maxi(0, debt - capacity), "debt": debt},
		"resources":
		{
			faction: {"capacity": capacity, "available": capacity},
			"generic": {"capacity": 0, "available": 0},
		},
		"zones":
		{
			"battlefield": {"count": 0, "cards": []},
			"hand": {"count": 0, "cards": []},
			"graveyard": {"count": 0, "cards": []},
			"processing_zone": {"count": 0, "cards": []},
			"exile": {"count": 0, "cards": []},
			"leader_zone": {"count": 0, "cards": []},
			"deck": {"count": 10},
			"operation_zone": {"count": 0, "cards": []},
		},
		"doctrine": {},
	}


func _view(p0: Dictionary, p1: Dictionary) -> Dictionary:
	return {"players": [p0, p1], "you": p0, "turn_number": 1, "active_seat": 0}


func _card(iid: int, seat: int, power: int, toughness: int, extra: Dictionary = {}) -> Dictionary:
	var card := {
		"instance_id": iid,
		"card_id": "u%d" % iid,
		"name": "Unit %d" % iid,
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"power": power,
		"toughness": toughness,
		"base_power": power,
		"base_toughness": toughness,
		"counters": {},
		"statuses": {},
		"capability_flags": [],
		"abilities": [],
		"keywords": [],
		"is_token": false,
	}
	for key in extra.keys():
		card[key] = extra[key]
	return card


func _battlefield_card(view: Dictionary, seat: int, card: Dictionary) -> void:
	var player: Dictionary = view["players"][seat]
	(player["zones"]["battlefield"]["cards"] as Array).append(card)
	player["zones"]["battlefield"]["count"] = (player["zones"]["battlefield"]["cards"] as Array).size()


func _hand_card(view: Dictionary, seat: int, card: Dictionary) -> void:
	var player: Dictionary = view["players"][seat]
	(player["zones"]["hand"]["cards"] as Array).append(card)
	player["zones"]["hand"]["count"] = (player["zones"]["hand"]["cards"] as Array).size()


func _answer_action(response: Dictionary, decision_id: int = 1) -> Dictionary:
	return {
		"actor": 0,
		"type": "answer_decision",
		"payload": {"decision_id": decision_id, "response": response},
	}


func test_debt_scoring_pay_unpaid_lethal_and_self_debt_avoidance() -> void:
	var p0 := _player(0, "government", 24, 3)
	var p1 := _player(1, "commerce", 24, 3)
	var view := _view(p0, p1)
	var paid_score: int = LaunchMechanics.debt_add_score(view, 0, 1, 2)
	var p1_low_cap := _player(1, "commerce", 24, 1)
	var unpaid_score: int = LaunchMechanics.debt_add_score(_view(p0, p1_low_cap), 0, 1, 2)
	assert_greater(unpaid_score, paid_score, "unpaid Debt points are valued above paid points")
	assert_less(LaunchMechanics.debt_add_score(view, 0, 0, 1), 0, "self-Debt is negative")
	var lethal_target := _player(1, "commerce", 1, 1, 1)
	var lethal_score: int = LaunchMechanics.debt_add_score(_view(p0, lethal_target), 0, 1, 1)
	assert_greater(lethal_score, 1000, "Debt add that makes collection lethal is prioritized")
	var self_lethal := _player(0, "government", 1, 1, 1)
	assert_less(
		LaunchMechanics.debt_add_score(_view(self_lethal, p1), 0, 0, 1), -1000, "self-Debt lethal is avoided by default"
	)
	var near_death := _player(0, "government", 1, 1, 2)
	assert_greater(
		LaunchMechanics.debt_remove_score(_view(near_death, p1), 0, 0, 1),
		1000,
		"paying Debt that prevents lethal is prioritized"
	)
	var enemy_debtor := _player(1, "commerce", 24, 3, 1)
	assert_less(
		LaunchMechanics.debt_remove_score(_view(p0, enemy_debtor), 0, 1, 1), 0, "removing enemy Debt is negative"
	)
	var capped := _player(1, "commerce", 24, 3, 2)
	assert_eq(LaunchMechanics.debt_add_score(_view(p0, capped), 0, 1, 2), 0, "Debt at cap 2 has no gain")
	var partial_cap := _player(1, "commerce", 24, 3, 1)
	assert_eq(
		LaunchMechanics.debt_add_score(_view(p0, partial_cap), 0, 1, 2),
		LaunchMechanics.debt_add_score(_view(p0, _player(1, "commerce", 24, 3, 0)), 0, 1, 1),
		"Debt gain clamps at cap 2",
	)


func test_ward_scoring_and_damage_absorption() -> void:
	var p0_high := _player(0, "government", 24, 2)
	var p0_low := _player(0, "government", 6, 2)
	var p1 := _player(1, "military", 24, 2)
	var high_score: int = LaunchMechanics.ward_score(_view(p0_high, p1), 0, 0, 2)
	var low_score: int = LaunchMechanics.ward_score(_view(p0_low, p1), 0, 0, 2)
	assert_greater(low_score, high_score, "Ward is worth more at low life")
	assert_greater(high_score, 0, "own Ward is positive")
	assert_less(LaunchMechanics.ward_score(_view(p0_high, p1), 0, 1, 2), 0, "enemy Ward is negative")
	var warded_max := _player(0, "government", 24, 2, 0, 30)
	assert_less(
		LaunchMechanics.ward_score(_view(warded_max, p1), 0, 0, 2),
		high_score,
		"existing Ward beyond expected damage reduces marginal value"
	)
	var warded := _player(0, "government", 24, 2, 0, 5)
	var absorb := LaunchMechanics.damage_after_ward(_view(warded, p1), 0, 7)
	assert_eq(int(absorb.get("absorbed", 0)), 5)
	assert_eq(int(absorb.get("life_damage", 0)), 2)
	var lethal_info := LaunchMechanics.damage_after_ward(_view(warded, p1), 0, 29)
	assert_true(bool(lethal_info.get("lethal", false)), "damage must beat life plus Ward to be lethal")
	var damage_score: int = LaunchEffects.score_damage_player(_view(p0_high, p1), 0, 3, 1)
	var warded_enemy := _player(1, "military", 24, 2, 0, 3)
	var warded_damage: int = LaunchEffects.score_damage_player(_view(p0_high, warded_enemy), 0, 3, 1)
	assert_less(warded_damage, damage_score, "enemy Ward absorbs damage and reduces its life pressure")


func test_banked_counter_thresholds_sinks_and_spend_costs() -> void:
	var p0 := _player(0, "military", 24, 2, 0, 0, 1)
	var p1 := _player(1, "underworld", 24, 2)
	var view := _view(p0, p1)
	var sink_card := _card(100, 0, 1, 1)
	sink_card["kind"] = "infrastructure"
	sink_card["zone"] = "hand"
	sink_card["abilities"] = [
		{
			"kind": "activated",
			"name": "Command Sink",
			"cost_components": [{"type": "spend_counter", "counter": "command", "amount": 2}],
			"effects": [{"op": "gain_life", "amount": 2}],
			"timing": "development",
		}
	]
	_hand_card(view, 0, sink_card)
	var info: Dictionary = LaunchMechanics.sink_threshold(view, 0, "command")
	assert_eq(int(info.get("min_cost", 0)), 2)
	assert_eq(int(info.get("sinks", 0)), 1)
	var unlock_score: int = LaunchMechanics.banked_counter_score(view, 0, 0, "command", 1)
	p0["command"] = 2
	(p0["counters"] as Dictionary)["command"] = 2
	var already_score: int = LaunchMechanics.banked_counter_score(view, 0, 0, "command", 1)
	assert_greater(unlock_score, already_score, "gain that unlocks a sink threshold is worth more")
	var capped := _player(0, "military", 24, 2, 0, 0, 5)
	assert_eq(LaunchMechanics.banked_counter_score(_view(capped, p1), 0, 0, "command", 1), 0)
	var max_leverage := _player(0, "underworld", 24, 2, 0, 0, 0, 6)
	assert_eq(LaunchMechanics.banked_counter_score(_view(max_leverage, p1), 0, 0, "leverage", 2), 0)
	var leverage_player := _player(0, "underworld", 24, 2, 0, 0, 0, 0)
	assert_greater(
		LaunchMechanics.banked_counter_score(_view(leverage_player, p1), 0, 0, "leverage", 2),
		0,
		"Leverage gain is positive"
	)
	assert_less(LaunchMechanics.banked_counter_score(view, 0, 1, "leverage", 2), 0, "enemy gain negative")
	assert_greater(LaunchMechanics.counter_spend_cost(view, 0, "command", 2), 0)
	var ability: Dictionary = (sink_card["abilities"] as Array)[0]
	var penalty: int = LaunchDecisions.ability_cost_penalty(view, 0, sink_card, ability, {})
	assert_greater(penalty, 0, "spend_counter cost contributes to ability opportunity cost")


func test_exert_opportunity_cost_and_assemble_pay_cost() -> void:
	var p0 := _player(0, "industry", 24, 2)
	var p1 := _player(1, "military", 24, 2)
	var view := _view(p0, p1)
	var small := _card(10, 0, 1, 1)
	var big := _card(11, 0, 4, 4, {"keywords": [{"id": "breakthrough", "params": {"n": 2}}]})
	_battlefield_card(view, 0, small)
	_battlefield_card(view, 0, big)
	var small_cost: int = LaunchMechanics.exert_opportunity_cost(view, 0, 10)
	var big_cost: int = LaunchMechanics.exert_opportunity_cost(view, 0, 11)
	assert_greater(big_cost, small_cost, "exerting a large attacker/blocker costs more opportunity")
	var assemble_small := {
		"decision_id": 1,
		"kind": "pay_cost",
		"seat": 0,
		"prompt": "Exert this unit to create 2 1/1 Citizen tokens?",
		"options": [{"option_id": "pay"}, {"option_id": "decline"}],
		"cost": [{"type": "commit", "target": "self_unit"}],
		"context": {"source_instance_id": 10},
	}
	var assemble_big := assemble_small.duplicate(true)
	(assemble_big["context"] as Dictionary)["source_instance_id"] = 11
	var small_pay: int = LaunchDecisions.decision_response_score(view, 0, assemble_small, {"pay": true})
	var big_pay: int = LaunchDecisions.decision_response_score(view, 0, assemble_big, {"pay": true})
	assert_greater(small_pay, 0, "Assemble token payoff beats small-unit exert cost")
	assert_less(big_pay, 0, "Assemble on a large attacker is declined by opportunity cost")
	var actions := [
		_answer_action({"pay": true}),
		_answer_action({"pay": false}),
	]
	var chosen_small := MechanicsScoringScript.choose_decision_action(view, 0, actions, assemble_small)
	assert_true(bool((chosen_small["payload"]["response"] as Dictionary).get("pay", false)))
	var chosen_big := MechanicsScoringScript.choose_decision_action(view, 0, actions, assemble_big)
	assert_false(bool((chosen_big["payload"]["response"] as Dictionary).get("pay", true)))


func test_pin_targets_and_warrant_target_decision() -> void:
	var p0 := _player(0, "government", 24, 2)
	var p1 := _player(1, "military", 24, 2)
	var view := _view(p0, p1)
	var strong := _card(20, 1, 3, 3)
	var weak := _card(21, 1, 1, 1)
	var pinned := _card(22, 1, 4, 4, {"pinned": true, "statuses": {"pinned": true}})
	var own := _card(23, 0, 3, 3)
	_battlefield_card(view, 0, own)
	_battlefield_card(view, 1, strong)
	_battlefield_card(view, 1, weak)
	_battlefield_card(view, 1, pinned)
	assert_greater(
		MechanicsScoringScript.pin_card_score(view, 0, strong),
		MechanicsScoringScript.pin_card_score(view, 0, weak),
		"stronger ready unit is a better pin target"
	)
	assert_eq(MechanicsScoringScript.pin_card_score(view, 0, pinned), 0, "already pinned target is skipped")
	assert_less(MechanicsScoringScript.pin_card_score(view, 0, own), 0, "pinning own unit is negative")
	var warrant_decision := {
		"decision_id": 2,
		"kind": "choose_targets",
		"seat": 0,
		"options":
		[
			{"option_id": "target_0", "target": {"instance_id": 20}},
			{"option_id": "target_1", "target": {"instance_id": 21}},
		],
		"min": 1,
		"max": 1,
		"context": {"effect_op": "add_status", "status": "pinned"},
	}
	var warrant_actions := [
		_answer_action({"targets": [{"instance_id": 20}]}, 2),
		_answer_action({"targets": [{"instance_id": 21}]}, 2),
	]
	var chosen := MechanicsScoringScript.choose_decision_action(view, 0, warrant_actions, warrant_decision)
	var picked: Array = (chosen["payload"]["response"] as Dictionary).get("targets", [])
	assert_eq(int((picked[0] as Dictionary).get("instance_id", -1)), 20, "Warrant picks strongest legal target")


func test_tokens_conscripts_and_must_attack_value() -> void:
	var p0 := _player(0, "military", 24, 2)
	var p1 := _player(1, "industry", 24, 2)
	var view := _view(p0, p1)
	var citizen_one: int = LaunchMechanics.token_creation_score(
		view, 0, {"op": "create_token", "token": "citizen_token", "count": 1}
	)
	var citizen_two: int = LaunchMechanics.token_creation_score(
		view, 0, {"op": "create_token", "token": "citizen_token", "count": 2}
	)
	assert_eq(citizen_two, citizen_one * 2, "token counts scale linearly")
	assert_greater(citizen_one, 0)
	var open_conscript: int = LaunchMechanics.token_creation_score(
		view, 0, {"op": "create_token", "token": "conscript_token", "count": 1}
	)
	_battlefield_card(view, 1, _card(50, 1, 2, 2))
	var blocked_conscript: int = LaunchMechanics.token_creation_score(
		view, 0, {"op": "create_token", "token": "conscript_token", "count": 1}
	)
	assert_less(blocked_conscript, open_conscript, "must_attack Conscript is worth less into a ready blocker")
	assert_less(
		LaunchMechanics.token_creation_score(view, 0, {"op": "create_token", "token": "conscript_token", "count": 1}),
		LaunchMechanics.token_creation_score(view, 0, {"op": "create_token", "token": "citizen_token", "count": 1}),
		"Conscript cannot block and is worth below a Citizen body into blockers"
	)


func test_breakthrough_vigil_combat_math_and_ward_lethal() -> void:
	var p0 := _player(0, "military", 24, 2)
	var p1 := _player(1, "government", 3, 2, 0, 2)
	var view := _view(p0, p1)
	var attacker := _card(60, 0, 4, 4, {"keywords": [{"id": "breakthrough", "params": {"n": 2}}]})
	var blocker := _card(61, 1, 1, 3, {"keywords": [{"id": "vigil", "params": {"n": 2}}]})
	_battlefield_card(view, 0, attacker)
	_battlefield_card(view, 1, blocker)
	var preview: Dictionary = MechanicsScoringScript.blocked_attack_preview(attacker, [blocker])
	assert_eq(int(preview.get("vigil_reduction", -1)), 2)
	assert_eq(int(preview.get("effective_power", -1)), 2)
	assert_eq(int(preview.get("player_damage", -1)), 0)
	var lethal_action := {
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 60, "target_seat": 1}]},
	}
	assert_false(
		MechanicsScoringScript.action_deals_lethal(view, 0, lethal_action), "4 power into life 3 + Ward 2 is not lethal"
	)
	p1["life"] = 1
	(p1["counters"] as Dictionary)["ward"] = 1
	assert_true(MechanicsScoringScript.action_deals_lethal(view, 0, lethal_action), "4 power beats life 1 + Ward 1")


func test_refit_and_buyout_choice_scoring_and_payment_selection() -> void:
	var p0 := _player(0, "industry", 24, 2)
	var p1 := _player(1, "commerce", 24, 2)
	var view := _view(p0, p1)
	var source := _card(30, 0, 2, 2)
	var donor := _card(31, 0, 1, 1, {"counters": {"+1/+1": 1}})
	var empty := _card(32, 0, 1, 1)
	_battlefield_card(view, 0, source)
	_battlefield_card(view, 0, donor)
	_battlefield_card(view, 0, empty)
	assert_greater(
		LaunchMechanics.refit_choice_score(view, 0, 30, donor, "Move up to 1 +1/+1 counters?"),
		LaunchMechanics.refit_choice_score(view, 0, 30, empty, "Move up to 1 +1/+1 counters?"),
		"Refit chooses a friendly unit that holds counters"
	)
	var refit_decision := {
		"decision_id": 3,
		"kind": "choose_cards",
		"seat": 0,
		"objective": "refit",
		"prompt": "Move up to 1 +1/+1 counters between this unit and another friendly unit?",
		"options": [{"instance_id": 31}, {"instance_id": 32}],
		"min": 1,
		"max": 1,
		"context": {"source_instance_id": 30, "objective": "refit"},
	}
	var refit_actions := [
		_answer_action({"instance_ids": [31]}, 3),
		_answer_action({"instance_ids": [32]}, 3),
	]
	var refit_chosen := MechanicsScoringScript.choose_decision_action(view, 0, refit_actions, refit_decision)
	assert_eq(
		int(((refit_chosen["payload"]["response"] as Dictionary)["instance_ids"] as Array)[0]),
		31,
		"Refit default chooses the donor with counters"
	)
	var token := _card(33, 0, 1, 1, {"is_token": true, "card_id": "citizen_token"})
	var expensive := _card(34, 0, 4, 4)
	_battlefield_card(view, 0, token)
	_battlefield_card(view, 0, expensive)
	var buyout_decision := {
		"decision_id": 4,
		"kind": "pay_cost",
		"seat": 0,
		"prompt": "Sacrifice another friendly unit to put 1 +1/+1 counters on this unit?",
		"options": [{"option_id": "pay"}, {"option_id": "decline"}],
		"cost": [{"type": "sacrifice", "target": "other_unit"}],
		"payment_options": [{"sacrifice": 33}, {"sacrifice": 34}],
		"context": {"source_instance_id": 30},
	}
	var buyout_actions := [
		_answer_action({"pay": true, "payment": {"sacrifice": 33}}, 4),
		_answer_action({"pay": true, "payment": {"sacrifice": 34}}, 4),
		_answer_action({"pay": false}, 4),
	]
	var buyout_chosen := MechanicsScoringScript.choose_decision_action(view, 0, buyout_actions, buyout_decision)
	var chosen_response: Dictionary = buyout_chosen["payload"]["response"]
	assert_true(bool(chosen_response.get("pay", false)), "Buyout pays when a cheap sacrifice exists")
	var chosen_payment: Dictionary = _as_dict_local(chosen_response.get("payment", {}))
	assert_eq(int(chosen_payment.get("sacrifice", -1)), 33, "Buyout sacrifices the Citizen token first")
	var expensive_only := buyout_decision.duplicate(true)
	expensive_only["payment_options"] = [{"sacrifice": 34}]
	var expensive_actions := [
		_answer_action({"pay": true, "payment": {"sacrifice": 34}}, 4),
		_answer_action({"pay": false}, 4),
	]
	var decline_chosen := MechanicsScoringScript.choose_decision_action(view, 0, expensive_actions, expensive_only)
	assert_false(
		bool((decline_chosen["payload"]["response"] as Dictionary).get("pay", true)),
		"Buyout declines sacrificing a large unit for one counter"
	)


func test_launch_op_keyword_and_decision_scoring() -> void:
	var p0 := _player(0, "government", 24, 2)
	var p1 := _player(1, "commerce", 24, 2)
	var view := _view(p0, p1)
	var enemy_unit := _card(70, 1, 2, 2)
	var own_unit := _card(71, 0, 2, 2, {"counters": {"+1/+1": 1}})
	_battlefield_card(view, 1, enemy_unit)
	_battlefield_card(view, 0, own_unit)
	assert_greater(
		HeuristicBotScript._score_effect(
			view,
			0,
			{"op": "add_counter", "counter": "debt", "amount": 1, "target": {"scope": "any_opponent"}},
			{"seat": 1}
		),
		0,
		"Assess/add Debt on an opponent is positive"
	)
	assert_greater(
		HeuristicBotScript._score_effect(
			view, 0, {"op": "add_counter", "counter": "leverage", "amount": 1, "target": {"scope": "self"}}, {"seat": 0}
		),
		0,
		"Extort/Leverage gain is positive"
	)
	assert_greater(
		HeuristicBotScript._score_effect(
			view, 0, {"op": "add_status", "status": "pinned", "target": {"scope": "opposing_unit"}}, {"instance_id": 70}
		),
		0,
		"Warrant/pin enemy is positive"
	)
	assert_less(
		HeuristicBotScript._score_effect(
			view,
			0,
			{"op": "add_counter", "counter": "+1/+1", "amount": 1, "target": {"scope": "friendly_unit"}},
			{"instance_id": 70}
		),
		0,
		"adding counters to an enemy unit is negative"
	)
	var mobilize_card := _card(72, 0, 2, 2, {"keywords": [{"id": "mobilize", "params": {"n": 2}}]})
	_battlefield_card(view, 0, mobilize_card)
	assert_greater(
		HeuristicBotScript._score_effect(view, 0, {"op": "move_counter", "counter": "+1/+1", "amount": 1}, {}),
		0,
		"Refit/move_counter between friendly units is positive"
	)
	assert_eq(LaunchMechanics.process_bonus(view, 0), 10, "Mobilize 2 adds processing payoff value")
	for keyword_id in LaunchMechanics.LAUNCH_KEYWORDS:
		var keyword_card := _card(80, 0, 1, 1, {"keywords": [{"id": keyword_id, "params": {"n": 1}}]})
		assert_greater(
			LaunchMechanics.card_keyword_value(view, 0, keyword_card, true),
			0,
			"keyword %s has positive card value" % str(keyword_id)
		)
	var may_node := {
		"op": "may",
		"cost": [{"type": "sacrifice", "target": "other_unit"}],
		"then": [{"op": "add_counter", "counter": "+1/+1", "amount": 1, "target": {"scope": "self"}}],
	}
	var cheap_token := _card(73, 0, 1, 1, {"is_token": true, "card_id": "citizen_token"})
	_battlefield_card(view, 0, cheap_token)
	assert_greater(
		HeuristicBotScript._score_effect(view, 0, may_node, {}, own_unit),
		0,
		"may node net value accounts for the sacrifice cost"
	)
	var choose_one := {
		"op": "choose_one",
		"modes":
		[
			{"effects": [{"op": "gain_life", "amount": 2, "target": {"scope": "self"}}]},
			{"effects": [{"op": "gain_life", "amount": 1, "target": {"scope": "self"}}]},
		],
	}
	assert_eq(HeuristicBotScript._score_effect(view, 0, choose_one, {}), 2 * 8, "choose_one scores the best legal mode")
	var for_each := {
		"op": "for_each",
		"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
		"body": [{"op": "gain_life", "amount": 1, "target": {"scope": "self"}}],
	}
	assert_eq(
		HeuristicBotScript._score_effect(view, 0, for_each, {}), 3 * 8, "for_each scales by matching friendly units"
	)
	var mode_decision := {
		"decision_id": 5,
		"kind": "choose_mode",
		"seat": 0,
		"options": [{"option_id": "mode_0", "mode": 0}, {"option_id": "mode_1", "mode": 1}],
	}
	var mode_chosen := MechanicsScoringScript.choose_decision_action(
		view, 0, [_answer_action({"option_id": "mode_1"}, 5), _answer_action({"option_id": "mode_0"}, 5)], mode_decision
	)
	assert_eq(
		str(((mode_chosen["payload"] as Dictionary)["response"] as Dictionary).get("option_id", "")),
		"mode_0",
		"choose_mode deterministic first legal option"
	)
	var order_decision := {
		"decision_id": 6,
		"kind": "order_items",
		"seat": 0,
		"options": [{"option_id": "trigger_0"}, {"option_id": "trigger_1"}],
	}
	var order_chosen := MechanicsScoringScript.choose_decision_action(
		view, 0, [_answer_action({"order": [0, 1]}, 6), _answer_action({"order": [1, 0]}, 6)], order_decision
	)
	assert_eq(
		(order_chosen["payload"]["response"] as Dictionary).get("order", []),
		[0, 1],
		"order_items preserves natural order by default"
	)
	var discard_decision := {
		"decision_id": 7,
		"kind": "choose_cards",
		"seat": 0,
		"objective": "discard",
		"options": [{"instance_id": 70}, {"instance_id": 71}],
		"min": 1,
		"max": 1,
		"context": {"objective": "discard"},
	}
	# Both options are in the public view; discard picks the lower keep value.
	var discard_chosen := MechanicsScoringScript.choose_decision_action(
		view,
		0,
		[_answer_action({"instance_ids": [70]}, 7), _answer_action({"instance_ids": [71]}, 7)],
		discard_decision
	)
	assert_eq(
		int(((discard_chosen["payload"]["response"] as Dictionary)["instance_ids"] as Array)[0]),
		70,
		"discard objective picks the lower-value card"
	)
	var lethal_cost_decision := {
		"decision_id": 8,
		"kind": "pay_cost",
		"seat": 0,
		"prompt": "Pay 2 life?",
		"options": [{"option_id": "pay"}, {"option_id": "decline"}],
		"cost": [{"type": "lose_life", "amount": 30}],
		"context": {},
	}
	var lethal_actions := [_answer_action({"pay": true}, 8), _answer_action({"pay": false}, 8)]
	var lethal_chosen := MechanicsScoringScript.choose_decision_action(view, 0, lethal_actions, lethal_cost_decision)
	assert_false(
		bool((lethal_chosen["payload"]["response"] as Dictionary).get("pay", true)),
		"pay_cost declines lethal life payment by default"
	)
	var confirm_decision := {
		"decision_id": 9,
		"kind": "confirm",
		"seat": 0,
		"prompt": "Use optional effect?",
		"options": [{"option_id": "yes"}, {"option_id": "no"}],
	}
	var confirm_chosen := MechanicsScoringScript.choose_decision_action(
		view, 0, [_answer_action({"accepted": false}, 9), _answer_action({"accepted": true}, 9)], confirm_decision
	)
	assert_true(bool((confirm_chosen["payload"]["response"] as Dictionary).get("accepted", false)))


func test_ai_reads_only_public_view_and_is_deterministic() -> void:
	for path in [
		"res://src/ai/launch_mechanics.gd",
		"res://src/ai/heuristic_bot.gd",
		"res://src/ai/mechanics_scoring.gd",
		"res://src/ai/heuristic_sacrifice.gd",
		"res://src/ai/exile_scores.gd",
	]:
		var file := FileAccess.open(path, FileAccess.READ)
		assert_true(file != null, "AI file should open: %s" % path)
		var text := file.get_as_text()
		for forbidden in [
			"get_player_view",
			"res://src/core/engine.gd",
			"GameEngineScript",
			"card_instances",
			"pending_triggers",
			"resolution_frames",
			"RandomNumberGenerator",
			"randi(",
		]:
			assert_false(text.contains(forbidden), "%s must not reference %s" % [path, forbidden])
	var p0 := _player(0, "government", 24, 2)
	var p1 := _player(1, "commerce", 24, 2)
	var view_a := _view(p0, p1.duplicate(true))
	_battlefield_card(view_a, 0, _card(90, 0, 1, 1))
	_battlefield_card(view_a, 1, _card(91, 1, 2, 2))
	var view_b: Dictionary = view_a.duplicate(true)
	# Opponent hidden hand/deck identities must not change a public-view decision.
	(view_b["players"][1] as Dictionary)["zones"]["hand"] = {"count": 3, "cards": [{"instance_id": 999}]}
	var decision := {
		"decision_id": 10,
		"kind": "choose_targets",
		"seat": 0,
		"options": [{"target": {"instance_id": 91}}],
		"min": 1,
		"max": 1,
		"context": {"effect_op": "deal_damage"},
	}
	var actions := [_answer_action({"targets": [{"instance_id": 91}]}, 10)]
	assert_eq(
		JSON.stringify(MechanicsScoringScript.choose_decision_action(view_a, 0, actions, decision)),
		JSON.stringify(MechanicsScoringScript.choose_decision_action(view_b, 0, actions, decision)),
		"hidden-zone changes must not affect public-view decisions"
	)
	var task := {
		"op": "for_each",
		"selector": {"controller": "friendly", "kinds": ["unit"]},
		"body": [{"op": "gain_life", "amount": 1, "target": {"scope": "self"}}]
	}
	assert_eq(
		HeuristicBotScript._score_effect(view_a, 0, task, {}),
		HeuristicBotScript._score_effect(view_b, 0, task, {}),
		"deterministic public-view scoring"
	)


func test_grant_capability_ai_scores_friendly_positive_and_enemy_negative() -> void:
	var p0 := _player(0, "government", 24, 2)
	var p1 := _player(1, "commerce", 24, 2)
	var view := _view(p0, p1)
	_battlefield_card(view, 0, _card(90, 0, 2, 2))
	_battlefield_card(view, 1, _card(91, 1, 2, 2))
	var evasion := {
		"op": "grant_capability",
		"capability": "cannot_be_blocked",
		"duration": "until_end_of_turn",
		"target": {"scope": "friendly_unit"},
	}
	var friendly_score: int = HeuristicBotScript._score_effect(view, 0, evasion, {"instance_id": 90})
	var enemy_score: int = HeuristicBotScript._score_effect(view, 0, evasion, {"instance_id": 91})
	assert_greater(friendly_score, 0, "granting evasion to own unit is positive")
	assert_less(enemy_score, 0, "granting evasion to enemy unit is negative")
	var restriction := evasion.duplicate(true)
	restriction["capability"] = "cannot_block"
	assert_less(
		HeuristicBotScript._score_effect(view, 0, restriction, {"instance_id": 90}),
		0,
		"granting cannot_block to own unit is a drawback",
	)
	assert_greater(
		HeuristicBotScript._score_effect(view, 0, restriction, {"instance_id": 91}),
		0,
		"granting cannot_block to enemy unit is positive",
	)


func _as_dict_local(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
