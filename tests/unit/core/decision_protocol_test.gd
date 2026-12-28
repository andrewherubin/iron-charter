extends "res://tests/framework/test_case.gd"
## RESET-15 acceptance tests: decision protocol, auto-resolution, rejection,
## AST nodes, mid-decision round-trip, projection safety, and legacy parity.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const DecisionManagerScript = preload("res://src/core/decision_manager.gd")
const AstNodesScript = preload("res://src/core/ast_nodes.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func _unit_card(card_id: String = "test_unit", abilities: Array = []) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id.capitalize(),
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"effects": [],
		"abilities": abilities,
	}


func _directive_card(effects: Array, card_id: String = "test_directive") -> Dictionary:
	return {
		"card_id": card_id,
		"name": "Test Directive",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 0,
		"toughness": 0,
		"effects": effects,
		"trigger": "",
		"may": false,
		"abilities": [],
	}


func _engine_at_development(own_deck: Array, config_extra: Dictionary = {}):
	var players: Array = [
		{"name": "P1", "primary_faction": "industry", "deck_config": own_deck},
		{
			"name": "P2",
			"primary_faction": "military",
			"deck_config": [_unit_card("opp_filler_1"), _unit_card("opp_filler_2")],
		},
	]
	var config := {"match_id": "decision_test", "seed": 7, "first_player_seat": 0, "players": players}
	for key in config_extra.keys():
		config[key] = config_extra[key]
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false),
		"start match"
	)
	assert_true(
		engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false),
		"start -> draw"
	)
	assert_true(
		engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false),
		"draw -> development"
	)
	return engine


func _play_directive(engine, card_id: String) -> Dictionary:
	for raw_id in engine.state.get_player(0).get("zones", {}).get("hand", []):
		var iid := int(raw_id)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if str(card.get("card_id", "")) == card_id:
			return (
				engine
				. submit_action(
					{
						"action_id": int(engine.state.next_action_id),
						"actor": 0,
						"type": "play_directive",
						"payload": {"instance_id": iid, "payment": {}},
					}
				)
			)
	return {"ok": false, "error": "CARD_NOT_IN_HAND"}


func _spawn_battlefield_unit(engine, seat: int, card_id: String, props: Dictionary = {}) -> int:
	var config := _unit_card(card_id)
	for key in props.keys():
		config[key] = props[key]
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


func _answer_actions(engine, seat: int = 0) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if (
			raw is Dictionary
			and str((raw as Dictionary).get("type", "")) == "answer_decision"
			and int((raw as Dictionary).get("actor", -1)) == seat
		):
			out.append(raw)
	return out


func _submit_answer(engine, decision_id: int, response: Dictionary, actor: int = 0) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "answer_decision",
				"payload": {"decision_id": decision_id, "response": response},
			}
		)
	)


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _pending_decision(engine) -> Dictionary:
	return DecisionManagerScript.active(engine)


func test_choose_cards_decision_and_binding() -> void:
	var effects: Array = [
		{
			"op": "choose",
			"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
			"min": 1,
			"max": 1,
			"prompt": "Choose a unit to empower",
		},
		{
			"op": "modify_stats",
			"power": 1,
			"toughness": 1,
			"duration": "permanent",
			"target_from": "chosen",
		},
	]
	var engine = _engine_at_development([_directive_card(effects, "choose_cards_directive")])
	var unit_a := _spawn_battlefield_unit(engine, 0, "own_unit_a")
	var unit_b := _spawn_battlefield_unit(engine, 0, "own_unit_b")
	var play := _play_directive(engine, "choose_cards_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_cards", "choose node opens choose_cards decision")
	var options: Array = decision.get("options", [])
	assert_eq(options.size(), 2, "two own battlefield units are legal options")
	var responses := _answer_actions(engine, 0)
	assert_eq(responses.size(), 2, "one legal answer per card option")
	# The owner projection carries options + legal responses.
	var owner_view: Dictionary = engine.get_player_view(0)
	var projected: Dictionary = (owner_view["pending_decisions"] as Array)[0]
	assert_eq(str(projected.get("kind", "")), "choose_cards")
	assert_eq((projected.get("options", []) as Array).size(), 2)
	assert_eq((projected.get("legal_responses", []) as Array).size(), 2)
	# Choose unit_b specifically.
	var response := {"instance_ids": [unit_b]}
	var answer := _submit_answer(engine, int(decision.get("decision_id", 0)), response)
	assert_true(answer.get("ok", false), "answer should resolve: %s" % str(answer))
	assert_true(_pending_decision(engine).is_empty(), "decision clears after answer")
	assert_eq(int(engine.state.card_instances[str(unit_a)].get("power", 0)), 1, "unselected unit unchanged")
	assert_eq(int(engine.state.card_instances[str(unit_b)].get("power", 0)), 2, "selected unit got +1 power")
	assert_eq(int(engine.state.card_instances[str(unit_b)].get("toughness", 0)), 3, "selected unit got +1 toughness")


func test_choose_cards_auto_resolves_singleton_mandatory() -> void:
	var effects: Array = [
		{
			"op": "choose",
			"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
			"min": 1,
			"max": 1,
		},
		{
			"op": "modify_stats",
			"power": 1,
			"toughness": 1,
			"duration": "permanent",
			"target_from": "chosen",
		},
	]
	var engine = _engine_at_development([_directive_card(effects, "singleton_directive")])
	var only_unit := _spawn_battlefield_unit(engine, 0, "only_unit")
	var play := _play_directive(engine, "singleton_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	assert_true(_pending_decision(engine).is_empty(), "mandatory singleton auto-resolves without a prompt")
	assert_eq(int(engine.state.card_instances[str(only_unit)].get("power", 0)), 2, "auto-selected unit got +1 power")
	var events: Array = play.get("events", [])
	assert_true(_events_of_type(events, "decision_requested").is_empty(), "auto-resolution does not prompt")
	var resolved := _events_of_type(events, "decision_resolved")
	assert_eq(resolved.size(), 1, "auto-resolution is logged")
	var payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_true(bool(payload.get("auto", false)), "auto-resolution event is marked auto")
	assert_eq(str(payload.get("decision_kind", "")), "choose_cards")


func test_choose_cards_own_hand_projection_is_hidden_from_opponent() -> void:
	var effects: Array = [
		{
			"op": "choose",
			"selector": {"controller": "friendly", "zone": "hand", "kinds": ["unit"]},
			"min": 1,
			"max": 1,
			"prompt": "Choose a hand card",
		}
	]
	var engine = _engine_at_development(
		[
			_directive_card(effects, "hand_choose_directive"),
			_unit_card("SECRET_HAND_CARD_A"),
			_unit_card("SECRET_HAND_CARD_B"),
		]
	)
	var play := _play_directive(engine, "hand_choose_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_cards")
	assert_eq((decision.get("options", []) as Array).size(), 2, "own hand units are legal options")
	var owner_view: Dictionary = engine.get_player_view(0)
	var owner_json := JSON.stringify(GameStateScript.canonicalize(owner_view))
	assert_true(owner_json.contains("SECRET_HAND_CARD_A"), "owner sees own hand option identity")
	var opponent_view: Dictionary = engine.get_player_view(1)
	var opponent_json := JSON.stringify(GameStateScript.canonicalize(opponent_view))
	assert_false(opponent_json.contains("SECRET_HAND_CARD_A"), "opponent must not see own-hand option card id")
	assert_false(opponent_json.contains("SECRET_HAND_CARD_B"), "opponent must not see own-hand option card id")
	assert_false(opponent_json.contains("SECRET HAND"), "opponent must not see option labels")
	assert_false(opponent_json.contains("legal_responses"), "opponent must not see legal responses")
	assert_false(opponent_json.contains("resolution_frames"), "PlayerView never exposes resolution frames")
	assert_false(opponent_json.contains('"seed"'), "PlayerView never exposes the match seed")
	var opp_pending: Array = opponent_view.get("pending_decisions", [])
	assert_eq(opp_pending.size(), 1)
	var opp_marker: Dictionary = opp_pending[0]
	assert_eq(opp_marker.keys().size(), 3, "opponent sees only decision_id/kind/seat marker")
	assert_eq(str(opp_marker.get("kind", "")), "choose_cards")
	assert_eq(int(opp_marker.get("seat", -1)), 0)
	assert_false(opp_marker.has("prompt"), "opponent marker carries no prompt")
	assert_false(opp_marker.has("options"), "opponent marker carries no options")


func test_choose_mode_decision_and_illegal_mode_exclusion() -> void:
	var mode_effects: Array = [
		{
			"op": "choose_one",
			"prompt": "Choose a mode",
			"modes":
			[
				{"label": "Gain 2 life", "effects": [{"op": "gain_life", "amount": 2}]},
				{"label": "Gain 3 life", "effects": [{"op": "gain_life", "amount": 3}]},
			],
		}
	]
	var engine = _engine_at_development([_directive_card(mode_effects, "mode_directive")])
	var play := _play_directive(engine, "mode_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_mode")
	var options: Array = decision.get("options", [])
	assert_eq(options.size(), 2)
	var answer := _submit_answer(engine, int(decision.get("decision_id", 0)), {"option_id": "mode_1"})
	assert_true(answer.get("ok", false), "mode answer should resolve: %s" % str(answer))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 33, "chosen mode 1 resolved")
	# Illegal mode is excluded and a single legal mode auto-selects at resolution.
	var conditional_effects: Array = [
		{
			"op": "choose_one",
			"modes":
			[
				{
					"label": "Illegal",
					"condition": {"op": "eq", "left": 1, "right": 2},
					"effects": [{"op": "gain_life", "amount": 5}],
				},
				{"label": "Legal", "effects": [{"op": "gain_life", "amount": 1}]},
			],
		}
	]
	var engine2 = _engine_at_development([_directive_card(conditional_effects, "mode_cond_directive")])
	var play2 := _play_directive(engine2, "mode_cond_directive")
	assert_true(play2.get("ok", false), "conditional directive should play: %s" % str(play2))
	assert_true(_pending_decision(engine2).is_empty(), "single legal mode auto-resolves")
	assert_eq(int(engine2.state.get_player(0).get("life", 0)), 31, "only legal mode resolved")
	assert_true(
		_events_of_type(play2.get("events", []), "decision_requested").is_empty(), "no prompt when one mode is legal"
	)


func test_if_node_and_choose_targets_decision() -> void:
	var effects: Array = [
		{
			"op": "if",
			"condition": {"op": "eq", "left": 2, "right": 2},
			"then":
			[
				{
					"op": "deal_damage",
					"amount": 2,
					"target": {"scope": "opposing_unit", "min": 1, "max": 1},
				}
			],
			"else": [{"op": "gain_life", "amount": 5}],
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "target_directive")])
	var opp_a := _spawn_battlefield_unit(engine, 1, "opp_unit_a", {"factions": ["military"]})
	var opp_b := _spawn_battlefield_unit(engine, 1, "opp_unit_b", {"factions": ["military"]})
	var play := _play_directive(engine, "target_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_targets")
	assert_eq((decision.get("options", []) as Array).size(), 2, "two opposing units are target options")
	var answer := _submit_answer(engine, int(decision.get("decision_id", 0)), {"targets": [{"instance_id": opp_a}]})
	assert_true(answer.get("ok", false), "target answer should resolve: %s" % str(answer))
	assert_false(
		engine.state.get_player(1).get("zones", {}).get("battlefield", []).has(opp_a),
		"lethal damage destroyed targeted unit"
	)
	assert_true(engine.state.get_player(1).get("zones", {}).get("battlefield", []).has(opp_b), "other unit survived")
	# False branch runs when condition fails.
	var false_effects: Array = [
		{
			"op": "if",
			"condition": {"op": "eq", "left": 1, "right": 2},
			"then": [{"op": "gain_life", "amount": 1}],
			"else": [{"op": "gain_life", "amount": 4}],
		}
	]
	var engine2 = _engine_at_development([_directive_card(false_effects, "if_false_directive")])
	var play2 := _play_directive(engine2, "if_false_directive")
	assert_true(play2.get("ok", false), "if false directive should play: %s" % str(play2))
	assert_eq(int(engine2.state.get_player(0).get("life", 0)), 34, "else branch resolved")


func test_confirm_may_decision_accept_and_decline() -> void:
	var effects: Array = [
		{
			"op": "may",
			"prompt": "Gain 3 life?",
			"then": [{"op": "gain_life", "amount": 3}],
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "confirm_directive")])
	var play := _play_directive(engine, "confirm_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "confirm")
	assert_eq(_answer_actions(engine, 0).size(), 2, "confirm has yes/no legal responses")
	var decline := _submit_answer(engine, int(decision.get("decision_id", 0)), {"accepted": false})
	assert_true(decline.get("ok", false), "decline should resolve: %s" % str(decline))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 30, "declined optional effect did nothing")
	var engine2 = _engine_at_development([_directive_card(effects, "confirm_directive")])
	assert_true(_play_directive(engine2, "confirm_directive").get("ok", false))
	var decision2 := _pending_decision(engine2)
	var accept := _submit_answer(engine2, int(decision2.get("decision_id", 0)), {"accepted": true})
	assert_true(accept.get("ok", false), "accept should resolve: %s" % str(accept))
	assert_eq(int(engine2.state.get_player(0).get("life", 0)), 33, "accepted optional effect resolved")


func test_confirm_auto_declines_optional_with_zero_legal_options() -> void:
	var effects: Array = [
		{
			"op": "may",
			"then":
			[
				{
					"op": "choose",
					"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
					"min": 1,
					"max": 1,
				},
				{"op": "gain_life", "amount": 3},
			],
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "empty_may_directive")])
	var play := _play_directive(engine, "empty_may_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	assert_true(_pending_decision(engine).is_empty(), "optional with zero legal options auto-declines")
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 30, "auto-declined optional did nothing")
	assert_true(
		_events_of_type(play.get("events", []), "decision_requested").is_empty(), "auto-decline does not prompt"
	)
	var resolved := _events_of_type(play.get("events", []), "decision_resolved")
	assert_eq(resolved.size(), 1)
	var payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_true(bool(payload.get("declined", false)), "auto-decline is logged")


func test_pay_cost_decision_pay_decline_and_unaffordable_auto_decline() -> void:
	var effects: Array = [
		{
			"op": "may",
			"prompt": "Pay 1 to gain 2 life?",
			"cost": {"generic": 1, "pips": {}},
			"then": [{"op": "gain_life", "amount": 2}],
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "pay_cost_directive")])
	var play := _play_directive(engine, "pay_cost_directive")
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "pay_cost")
	assert_eq(_answer_actions(engine, 0).size(), 2, "pay/decline responses")
	var available_before := int(engine.state.get_player(0)["resources"]["industry"]["available"])
	var pay := _submit_answer(engine, int(decision.get("decision_id", 0)), {"pay": true})
	assert_true(pay.get("ok", false), "pay answer should resolve: %s" % str(pay))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 32, "paid optional effect resolved")
	assert_eq(
		int(engine.state.get_player(0)["resources"]["industry"]["available"]),
		available_before - 1,
		"cost resource was paid"
	)
	var engine2 = _engine_at_development([_directive_card(effects, "pay_cost_directive")])
	assert_true(_play_directive(engine2, "pay_cost_directive").get("ok", false))
	var decision2 := _pending_decision(engine2)
	var decline := _submit_answer(engine2, int(decision2.get("decision_id", 0)), {"pay": false})
	assert_true(decline.get("ok", false), "decline should resolve: %s" % str(decline))
	assert_eq(int(engine2.state.get_player(0).get("life", 0)), 30, "declined paid effect did nothing")
	assert_eq(
		int(engine2.state.get_player(0)["resources"]["industry"]["available"]),
		available_before,
		"declined cost was not paid"
	)
	var expensive_effects: Array = [
		{
			"op": "may",
			"cost": {"generic": 5, "pips": {}},
			"then": [{"op": "gain_life", "amount": 2}],
		}
	]
	var engine3 = _engine_at_development([_directive_card(expensive_effects, "expensive_directive")])
	var play3 := _play_directive(engine3, "expensive_directive")
	assert_true(play3.get("ok", false), "expensive directive should play: %s" % str(play3))
	assert_true(_pending_decision(engine3).is_empty(), "unaffordable optional cost auto-declines")
	assert_eq(int(engine3.state.get_player(0).get("life", 0)), 30, "unaffordable effect did not resolve")


func test_order_items_canonical_trigger_order() -> void:
	var twin_abilities: Array = [
		{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 1}]},
		{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 2}]},
	]
	var engine = _engine_at_development([], {"decision_protocol": "canonical"})
	var attacker := _spawn_battlefield_unit(engine, 0, "twin_unit", {"abilities": twin_abilities})
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		),
		"development -> combat"
	)
	var attack := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": attacker, "target_seat": 1}]},
			}
		)
	)
	assert_true(attack.get("ok", false), "attack should declare: %s" % str(attack))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "order_items")
	assert_eq((decision.get("options", []) as Array).size(), 2)
	var answer := _submit_answer(engine, int(decision.get("decision_id", 0)), {"order": [1, 0]})
	assert_true(answer.get("ok", false), "order answer should resolve: %s" % str(answer))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 33, "both ordered triggers resolved")
	var resolved_order: Array = []
	for raw_event in answer.get("events", []):
		if raw_event is Dictionary and str((raw_event as Dictionary).get("type", "")) == "ability_trigger_resolved":
			resolved_order.append(
				int(((raw_event as Dictionary).get("payload", {}) as Dictionary).get("ability_index", -1))
			)
	assert_eq(resolved_order, [1, 0], "chosen order controls trigger resolution order")


func test_legacy_trigger_order_parity_default_protocol() -> void:
	var twin_abilities: Array = [
		{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 1}]},
		{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 2}]},
	]
	var engine = _engine_at_development([])
	var attacker := _spawn_battlefield_unit(engine, 0, "twin_unit", {"abilities": twin_abilities})
	assert_eq(str(engine.state.decision_protocol), "legacy")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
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
	assert_eq(str(engine.state.pending_decision.get("type", "")), "trigger_order", "legacy flow stays intact")
	assert_true(engine.state.pending_decisions.is_empty())
	var state_dict: Dictionary = engine.state.to_dict()
	assert_false(state_dict.has("pending_decisions"), "legacy state omits canonical pending field")
	assert_false(state_dict.has("resolution_frames"), "legacy state omits canonical frames field")


func test_for_each_deterministic_snapshot_iteration() -> void:
	var effects: Array = [
		{
			"op": "for_each",
			"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
			"body":
			[
				{
					"op": "modify_stats",
					"power": 1,
					"toughness": 1,
					"duration": "permanent",
					"target_from": "for_each_item",
				}
			],
		},
		{"op": "gain_life", "amount": 1},
	]
	var hashes: Array = []
	for _run in range(2):
		var engine = _engine_at_development([_directive_card(effects, "foreach_directive")])
		var unit_a := _spawn_battlefield_unit(engine, 0, "foreach_a")
		var unit_b := _spawn_battlefield_unit(engine, 0, "foreach_b")
		var play := _play_directive(engine, "foreach_directive")
		assert_true(play.get("ok", false), "for_each directive should play: %s" % str(play))
		assert_true(_pending_decision(engine).is_empty(), "for_each iteration does not prompt")
		assert_eq(int(engine.state.card_instances[str(unit_a)].get("power", 0)), 2)
		assert_eq(int(engine.state.card_instances[str(unit_b)].get("power", 0)), 2)
		assert_eq(int(engine.state.get_player(0).get("life", 0)), 31, "following effect ran after loop")
		hashes.append(engine.state.state_hash())
	assert_eq(hashes[0], hashes[1], "for_each iteration order and result are deterministic")


func test_stale_duplicate_out_of_turn_rejection_without_mutation() -> void:
	var effects: Array = [
		{
			"op": "choose_one",
			"modes":
			[
				{"label": "Gain 1", "effects": [{"op": "gain_life", "amount": 1}]},
				{"label": "Gain 2", "effects": [{"op": "gain_life", "amount": 2}]},
			],
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "reject_directive")])
	assert_true(_play_directive(engine, "reject_directive").get("ok", false))
	var decision := _pending_decision(engine)
	var decision_id := int(decision.get("decision_id", 0))
	var hash_before: String = engine.state.state_hash()
	var next_action_before := int(engine.state.next_action_id)
	# Out-of-turn (wrong seat) rejection.
	var wrong_actor := _submit_answer(engine, decision_id, {"option_id": "mode_0"}, 1)
	assert_false(wrong_actor.get("ok", true))
	assert_eq(str(wrong_actor.get("error", "")), "NOT_DECISION_CONTROLLER")
	assert_eq(engine.state.state_hash(), hash_before, "out-of-turn rejection does not mutate state")
	assert_eq(engine.state.next_action_id, next_action_before, "rejected action_id is not consumed")
	# Stale decision id rejection.
	var stale := _submit_answer(engine, decision_id + 100, {"option_id": "mode_0"}, 0)
	assert_false(stale.get("ok", true))
	assert_eq(str(stale.get("error", "")), "DECISION_STALE")
	assert_eq(engine.state.state_hash(), hash_before, "stale rejection does not mutate state")
	# Invalid response shape rejection.
	var invalid := _submit_answer(engine, decision_id, {"option_id": "mode_99"}, 0)
	assert_false(invalid.get("ok", true))
	assert_eq(str(invalid.get("error", "")), "INVALID_DECISION_RESPONSE")
	assert_eq(engine.state.state_hash(), hash_before, "invalid response rejection does not mutate state")
	var bad_confirm := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "answer_decision",
				"payload": {"decision_id": decision_id, "response": {"accepted": true}},
			}
		)
	)
	assert_false(bad_confirm.get("ok", true))
	assert_eq(str(bad_confirm.get("error", "")), "INVALID_DECISION_RESPONSE")
	assert_eq(engine.state.state_hash(), hash_before)
	# Other actions are blocked while a canonical decision is pending.
	var blocked := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
	)
	assert_false(blocked.get("ok", true))
	assert_eq(str(blocked.get("error", "")), "PENDING_DECISION")
	assert_eq(engine.state.state_hash(), hash_before)
	# Valid answer resolves, then duplicate is rejected.
	var valid := _submit_answer(engine, decision_id, {"option_id": "mode_1"}, 0)
	assert_true(valid.get("ok", false), "valid answer should resolve: %s" % str(valid))
	var hash_after: String = engine.state.state_hash()
	assert_ne(hash_after, hash_before, "valid answer mutates state")
	var duplicate := _submit_answer(engine, decision_id, {"option_id": "mode_1"}, 0)
	assert_false(duplicate.get("ok", true))
	assert_eq(str(duplicate.get("error", "")), "DECISION_ALREADY_ANSWERED")
	assert_eq(engine.state.state_hash(), hash_after, "duplicate rejection does not mutate state")
	# No pending decision -> NO_PENDING_DECISION.
	var no_pending := _submit_answer(engine, decision_id + 1, {"option_id": "mode_1"}, 0)
	assert_false(no_pending.get("ok", true))
	assert_eq(str(no_pending.get("error", "")), "NO_PENDING_DECISION")
	assert_eq(engine.state.state_hash(), hash_after)


func test_mid_decision_clone_serialize_hash_round_trip() -> void:
	var effects: Array = [
		{
			"op": "choose_one",
			"modes":
			[
				{"label": "Gain 2", "effects": [{"op": "gain_life", "amount": 2}]},
				{"label": "Gain 3", "effects": [{"op": "gain_life", "amount": 3}]},
			],
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "roundtrip_directive")])
	assert_true(_play_directive(engine, "roundtrip_directive").get("ok", false))
	assert_false(engine.state.resolution_frames.is_empty(), "mid-decision resolution frames are stored")
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_mode")
	var hash_mid: String = engine.state.state_hash()
	var cloned_state = engine.state.clone()
	assert_eq(cloned_state.state_hash(), hash_mid, "clone preserves mid-decision hash")
	assert_eq(
		JSON.stringify(GameStateScript.canonicalize(cloned_state.to_dict())),
		JSON.stringify(GameStateScript.canonicalize(engine.state.to_dict())),
		"clone preserves canonical mid-decision state"
	)
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), hash_mid, "serialize/deserialize preserves mid-decision hash")
	assert_eq(_pending_decision(restored).get("decision_id", -1), decision.get("decision_id", -2))
	assert_false(restored.state.resolution_frames.is_empty(), "restored engine keeps resolution frames")
	var parsed = JSON.parse_string(JSON.stringify(engine.serialize()))
	assert_true(parsed is Dictionary, "JSON round-trip parses")
	var restored_json = GameEngineScript.deserialize(parsed)
	assert_eq(restored_json.state.state_hash(), hash_mid, "JSON round-trip preserves mid-decision hash")
	for candidate in [engine, restored, restored_json]:
		assert_true(
			_submit_answer(candidate, int(decision.get("decision_id", 0)), {"option_id": "mode_1"}, 0).get("ok", false),
			"mid-decision answer should resume after round-trip"
		)
	assert_eq(engine.state.state_hash(), restored.state.state_hash(), "original and deserialized finish identically")
	assert_eq(engine.state.state_hash(), restored_json.state.state_hash(), "JSON round-trip finishes identically")
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 33)
	assert_true(engine.state.resolution_frames.is_empty(), "frames clear after decision resumes")


func test_false_optional_choose_declines_on_optional_choose() -> void:
	var effects: Array = [
		{
			"op": "choose",
			"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
			"min": 1,
			"max": 1,
			"optional": true,
			"purpose": "discard",
		}
	]
	var engine = _engine_at_development([_directive_card(effects, "optional_choose_directive")])
	var unit_a := _spawn_battlefield_unit(engine, 0, "optional_a")
	var unit_b := _spawn_battlefield_unit(engine, 0, "optional_b")
	var play := _play_directive(engine, "optional_choose_directive")
	assert_true(play.get("ok", false), "optional choose directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_cards")
	var decline := _submit_answer(engine, int(decision.get("decision_id", 0)), {"instance_ids": []})
	assert_true(decline.get("ok", false), "optional choose accepts decline response: %s" % str(decline))
	assert_true(_pending_decision(engine).is_empty())
	assert_true(engine.state.card_instances.has(str(unit_a)))
	assert_true(engine.state.card_instances.has(str(unit_b)))


func test_content_runtime_v2_ast_mapping_and_execution() -> void:
	var v2_card := {
		"schema_version": 2,
		"id": "v2_ast_directive",
		"name": "V2 AST Directive",
		"generation": "gen-01",
		"factions": ["industry"],
		"type": "directive",
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Choose one.",
		"tags": [],
		"tier": "tier_1",
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Cast",
				"timing": "development",
				"effects":
				[
					{
						"op": "choose_one",
						"modes":
						[
							{"label": "Heal", "effects": [{"op": "gain_life", "amount": 2}]},
							{"label": "More", "effects": [{"op": "gain_life", "amount": 3}]},
						],
					}
				],
			}
		],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(v2_card)
	var effects: Array = runtime.get("effects", [])
	assert_eq(effects.size(), 1)
	assert_eq(str((effects[0] as Dictionary).get("op", "")), "choose_one")
	var modes: Array = (effects[0] as Dictionary).get("modes", [])
	assert_eq(modes.size(), 2)
	assert_eq(str((((modes[0] as Dictionary).get("effects", []) as Array)[0] as Dictionary).get("op", "")), "gain_life")
	var engine = _engine_at_development([runtime])
	var play := _play_directive(engine, "v2_ast_directive")
	assert_true(play.get("ok", false), "compiled v2 AST directive should play: %s" % str(play))
	var decision := _pending_decision(engine)
	assert_eq(str(decision.get("kind", "")), "choose_mode")
	var answer := _submit_answer(engine, int(decision.get("decision_id", 0)), {"option_id": "mode_1"})
	assert_true(answer.get("ok", false))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 33)


func test_ai_default_policies_cover_every_decision_kind() -> void:
	var cases: Array = [
		{
			"kind": "choose_cards",
			"decision":
			{
				"decision_id": 9,
				"kind": "choose_cards",
				"seat": 0,
				"min": 1,
				"max": 1,
				"options":
				[
					{"option_id": "card_1", "instance_id": 1, "label": "A", "kind": "unit"},
					{"option_id": "card_2", "instance_id": 2, "label": "B", "kind": "unit"},
				],
				"legal_responses": [{"instance_ids": [1]}, {"instance_ids": [2]}],
			},
		},
		{
			"kind": "choose_mode",
			"decision":
			{
				"decision_id": 10,
				"kind": "choose_mode",
				"seat": 0,
				"options":
				[
					{"option_id": "mode_0", "mode": 0, "label": "One"},
					{"option_id": "mode_1", "mode": 1, "label": "Two"},
				],
				"legal_responses": [{"option_id": "mode_0"}, {"option_id": "mode_1"}],
			},
		},
		{
			"kind": "choose_targets",
			"decision":
			{
				"decision_id": 11,
				"kind": "choose_targets",
				"seat": 0,
				"options":
				[
					{"option_id": "target_0", "target": {"instance_id": 10}, "label": "Enemy"},
					{"option_id": "target_1", "target": {"instance_id": 11}, "label": "Enemy 2"},
				],
				"legal_responses": [{"targets": [{"instance_id": 10}]}, {"targets": [{"instance_id": 11}]}],
			},
		},
		{
			"kind": "confirm",
			"decision":
			{
				"decision_id": 12,
				"kind": "confirm",
				"seat": 0,
				"legal_responses": [{"accepted": true}, {"accepted": false}],
			},
		},
		{
			"kind": "pay_cost",
			"decision":
			{
				"decision_id": 13,
				"kind": "pay_cost",
				"seat": 0,
				"legal_responses": [{"pay": true}, {"pay": false}],
			},
		},
		{
			"kind": "order_items",
			"decision":
			{
				"decision_id": 14,
				"kind": "order_items",
				"seat": 0,
				"options": [{"option_id": "item_0"}, {"option_id": "item_1"}],
				"legal_responses": [{"order": [0, 1]}, {"order": [1, 0]}],
			},
		},
	]
	for raw_case in cases:
		var case: Dictionary = raw_case
		var decision: Dictionary = case["decision"]
		var view := {
			"pending_decision": {},
			"pending_decisions": [decision],
			"active_seat": 0,
			"phase": 3,
			"players":
			[
				{"seat": 0, "life": 30, "status": 0, "zones": {"battlefield": {"cards": []}}},
				{"seat": 1, "life": 30, "status": 0, "zones": {"battlefield": {"cards": []}}},
			],
			"you": {"seat": 0, "life": 30, "zones": {"battlefield": {"cards": []}}},
		}
		var legal: Array = []
		for raw_response in decision.get("legal_responses", []):
			(
				legal
				. append(
					{
						"actor": 0,
						"type": "answer_decision",
						"payload":
						{
							"decision_id": int(decision.get("decision_id", 0)),
							"decision_kind": str(case["kind"]),
							"response": raw_response,
						},
					}
				)
			)
		var picked: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
		assert_true(not picked.is_empty(), "%s AI should choose an answer action" % str(case["kind"]))
		assert_eq(str(picked.get("type", "")), "answer_decision", "%s AI picks answer_decision" % str(case["kind"]))
		var second: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
		assert_eq(picked, second, "%s AI policy is deterministic" % str(case["kind"]))
		var payload: Dictionary = picked.get("payload", {})
		assert_eq(int(payload.get("decision_id", -1)), int(decision.get("decision_id", 0)))
