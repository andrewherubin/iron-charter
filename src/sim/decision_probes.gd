class_name DecisionProbes
extends RefCounted
## Deterministic scenario probes for every launch decision kind (RESET-15)
## plus the for_each AST node. Each probe drives the real validated engine
## action protocol (`answer_decision`) in a tiny synthetic match.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


static func run() -> Dictionary:
	var results: Dictionary = {}
	var errors: Array = []
	_probe_choose_cards(results, errors)
	_probe_choose_mode(results, errors)
	_probe_choose_targets(results, errors)
	_probe_confirm(results, errors)
	_probe_pay_cost(results, errors)
	_probe_pay_cost_components(results, errors)
	_probe_order_items(results, errors)
	_probe_for_each_ast(results, errors)
	_probe_hidden_zone_search(results, errors)
	var ast_exercised: Array = []
	for raw_result in results.values():
		if raw_result is Dictionary:
			for raw_node in (raw_result as Dictionary).get("ast_nodes", []):
				if not ast_exercised.has(str(raw_node)):
					ast_exercised.append(str(raw_node))
	ast_exercised.sort()
	return {
		"ok": errors.is_empty(),
		"results": results,
		"ast_nodes_exercised": ast_exercised,
		"errors": errors,
	}


static func _directive_runtime(effects: Array, card_id: String) -> Dictionary:
	return {
		"card_id": card_id,
		"name": "Decision Probe %s" % card_id,
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 0,
		"toughness": 0,
		"effects": effects.duplicate(true),
		"trigger": "",
		"may": false,
		"abilities": [],
	}


static func _unit_runtime(card_id: String, abilities: Array = []) -> Dictionary:
	return {
		"card_id": card_id,
		"name": "Decision Probe Unit",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"effects": [],
		"abilities": abilities.duplicate(true),
	}


static func _submit(engine, action: Dictionary) -> Dictionary:
	var to_submit: Dictionary = action.duplicate(true)
	to_submit["action_id"] = int(engine.state.next_action_id)
	return engine.submit_action(to_submit)


static func _engine(own_deck: Array, config_extra: Dictionary = {}) -> GameEngine:
	var opp_deck: Array = []
	var filler := _unit_runtime("decision_probe_filler")
	for _i in range(6):
		opp_deck.append(filler.duplicate(true))
	var config := {
		"match_id": "decision_probe",
		"seed": 4242,
		"first_player_seat": 0,
		"players":
		[
			{"name": "Probe", "primary_faction": "industry", "deck_config": own_deck},
			{"name": "Opponent", "primary_faction": "military", "deck_config": opp_deck},
		],
	}
	for key in config_extra.keys():
		config[key] = config_extra[key]
	var engine = GameEngineScript.create_match(config)
	_submit(engine, {"actor": 0, "type": "start_match", "payload": {}})
	_submit(engine, {"actor": 0, "type": "end_phase", "payload": {}})
	_submit(engine, {"actor": 0, "type": "end_phase", "payload": {}})
	return engine


static func _spawn(engine, seat: int, runtime: Dictionary, ready: bool) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


static func _hand_card_id(engine, card_id: String) -> int:
	var found := -1
	for raw_id in engine.state.get_player(0).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			found = int(raw_id)
			break
	return found


static func _play_directive(engine, card_id: String) -> Dictionary:
	return {
		"actor": 0,
		"type": "play_directive",
		"payload": {"instance_id": _hand_card_id(engine, card_id), "payment": {}},
	}


static func _find_answer(engine) -> Dictionary:
	var chosen: Dictionary = {}
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "answer_decision":
			chosen = raw_action
			break
	return chosen


static func _decision_events(engine, kind: String) -> Dictionary:
	var requested := false
	var resolved := false
	for raw_event in engine.event_log:
		if raw_event is Dictionary:
			var event: Dictionary = raw_event
			var etype := str(event.get("type", ""))
			var payload: Dictionary = event.get("payload", {}) if event.get("payload", {}) is Dictionary else {}
			if etype == "decision_requested" and str(payload.get("decision_kind", "")) == kind:
				requested = true
			if etype == "decision_resolved" and str(payload.get("decision_kind", "")) == kind:
				if not bool(payload.get("auto", false)):
					resolved = true
	return {"requested": requested, "resolved": resolved}


static func _run_decision_probe(
	kind: String, engine, trigger_action: Dictionary, ast_nodes: Array, results: Dictionary, errors: Array
) -> void:
	var trigger_result := _submit(engine, trigger_action)
	var ok := bool(trigger_result.get("ok", false))
	if not ok:
		errors.append({"probe": kind, "error": "TRIGGER_REJECTED:%s" % str(trigger_result.get("error", ""))})
	var decision: Dictionary = DecisionManager.active(engine)
	if decision.is_empty():
		ok = false
		errors.append({"probe": kind, "error": "NO_PENDING_DECISION"})
	elif str(decision.get("kind", "")) != kind:
		ok = false
		errors.append({"probe": kind, "error": "WRONG_KIND:%s" % str(decision.get("kind", ""))})
	var answer_action := _find_answer(engine) if ok else {}
	if ok and answer_action.is_empty():
		ok = false
		errors.append({"probe": kind, "error": "NO_LEGAL_ANSWER"})
	if not answer_action.is_empty():
		var answer_result := _submit(engine, answer_action)
		if not bool(answer_result.get("ok", false)):
			ok = false
			errors.append({"probe": kind, "error": "ANSWER_REJECTED:%s" % str(answer_result.get("error", ""))})
	var events := _decision_events(engine, kind)
	if not bool(events.get("requested", false)):
		ok = false
		errors.append({"probe": kind, "error": "MISSING_DECISION_REQUESTED_EVENT"})
	if not bool(events.get("resolved", false)):
		ok = false
		errors.append({"probe": kind, "error": "MISSING_DECISION_RESOLVED_EVENT"})
	results[kind] = {
		"ok": ok,
		"kind": kind,
		"requested": bool(events.get("requested", false)),
		"answered": bool(events.get("resolved", false)),
		"ast_nodes": ast_nodes.duplicate(),
		"decision": decision.duplicate(true),
	}


static func _probe_hidden_zone_search(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[{"op": "look_top_select", "count": 3, "take": 1}], "decision_probe_hidden_zone_search"
	)
	var own_deck: Array = []
	for _i in range(8):
		own_deck.append(directive.duplicate(true))
	var engine = _engine(own_deck)
	_run_decision_probe(
		"hidden_zone_search",
		engine,
		_play_directive(engine, "decision_probe_hidden_zone_search"),
		[],
		results,
		errors,
	)


static func _probe_choose_cards(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "choose",
				"selector": {"controller": "friendly", "zone": "hand", "kinds": ["unit"]},
				"min": 1,
				"max": 1,
				"prompt": "Choose a card",
			}
		],
		"decision_probe_choose_cards"
	)
	var own_deck: Array = [
		directive,
		_unit_runtime("decision_probe_unit_a"),
		_unit_runtime("decision_probe_unit_b"),
	]
	var engine = _engine(own_deck)
	_run_decision_probe(
		"choose_cards", engine, _play_directive(engine, "decision_probe_choose_cards"), ["choose"], results, errors
	)


static func _probe_choose_mode(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "choose_one",
				"prompt": "Choose a mode",
				"modes":
				[
					{"label": "Gain 1 life", "effects": [{"op": "gain_life", "amount": 1}]},
					{"label": "Gain 2 life", "effects": [{"op": "gain_life", "amount": 2}]},
				],
			}
		],
		"decision_probe_choose_mode"
	)
	var engine = _engine([directive])
	_run_decision_probe(
		"choose_mode", engine, _play_directive(engine, "decision_probe_choose_mode"), ["choose_one"], results, errors
	)


static func _probe_choose_targets(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "if",
				"condition": true,
				"then":
				[
					{
						"op": "deal_damage",
						"amount": 2,
						"target": {"scope": "opposing_unit", "min": 1, "max": 1},
					}
				],
			}
		],
		"decision_probe_choose_targets"
	)
	var engine = _engine([directive])
	var opp_a := _spawn(engine, 1, _unit_runtime("decision_probe_opp_a"), false)
	var opp_b := _spawn(engine, 1, _unit_runtime("decision_probe_opp_b"), false)
	if opp_a < 0 or opp_b < 0:
		errors.append({"probe": "choose_targets", "error": "SPAWN_FAILED"})
	_run_decision_probe(
		"choose_targets", engine, _play_directive(engine, "decision_probe_choose_targets"), ["if"], results, errors
	)


static func _probe_confirm(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "may",
				"prompt": "Use optional effect?",
				"then": [{"op": "gain_life", "amount": 3}],
			}
		],
		"decision_probe_confirm"
	)
	var engine = _engine([directive])
	_run_decision_probe("confirm", engine, _play_directive(engine, "decision_probe_confirm"), ["may"], results, errors)


static func _probe_pay_cost(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "may",
				"prompt": "Pay the cost?",
				"cost": {"generic": 1, "pips": {}},
				"then": [{"op": "gain_life", "amount": 2}],
			}
		],
		"decision_probe_pay_cost"
	)
	var engine = _engine([directive])
	_run_decision_probe(
		"pay_cost", engine, _play_directive(engine, "decision_probe_pay_cost"), ["may"], results, errors
	)


static func _probe_pay_cost_components(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "may",
				"prompt": "Pay 1 life for 2 life?",
				"cost": [{"type": "lose_life", "amount": 1}],
				"then": [{"op": "gain_life", "amount": 2}],
			}
		],
		"decision_probe_pay_cost_components"
	)
	var engine = _engine([directive])
	var trigger_result := _submit(engine, _play_directive(engine, "decision_probe_pay_cost_components"))
	var ok := bool(trigger_result.get("ok", false))
	var decision: Dictionary = DecisionManager.active(engine)
	if not ok or str(decision.get("kind", "")) != "pay_cost":
		ok = false
		errors.append({"probe": "pay_cost_components", "error": "NO_COMPONENT_PAY_COST_DECISION"})
	var answer_action := _find_answer(engine) if ok else {}
	if ok and answer_action.is_empty():
		ok = false
		errors.append({"probe": "pay_cost_components", "error": "NO_LEGAL_ANSWER"})
	if not answer_action.is_empty():
		var answer_result := _submit(engine, answer_action)
		if not bool(answer_result.get("ok", false)):
			ok = false
			errors.append({"probe": "pay_cost_components", "error": "ANSWER_REJECTED"})
	var events := _decision_events(engine, "pay_cost")
	if ok and (not bool(events.get("requested", false)) or not bool(events.get("resolved", false))):
		ok = false
		errors.append({"probe": "pay_cost_components", "error": "MISSING_DECISION_EVENTS"})
	results["pay_cost"] = {
		"ok": ok,
		"kind": "pay_cost",
		"requested": bool(events.get("requested", false)),
		"answered": bool(events.get("resolved", false)),
		"ast_nodes": ["may"],
		"decision": decision.duplicate(true),
	}
	# Exercise choose_one from a schema-v2 directive through ContentRuntime AST mapping.
	var modal_directive := _directive_runtime(
		[
			{
				"op": "choose_one",
				"prompt": "Choose a mode",
				"modes":
				[
					{"label": "Gain 1", "effects": [{"op": "gain_life", "amount": 1}]},
					{"label": "Gain 2", "effects": [{"op": "gain_life", "amount": 2}]},
				],
			}
		],
		"decision_probe_choose_mode_modal"
	)
	var modal_engine = _engine([modal_directive])
	_run_decision_probe(
		"choose_mode",
		modal_engine,
		_play_directive(modal_engine, "decision_probe_choose_mode_modal"),
		["choose_one"],
		results,
		errors,
	)


static func _probe_order_items(results: Dictionary, errors: Array) -> void:
	var twin_unit := _unit_runtime(
		"decision_probe_twin_unit",
		[
			{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 1}]},
			{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 2}]},
		]
	)
	var engine = _engine([], {"decision_protocol": "canonical"})
	var attacker_id := _spawn(engine, 0, twin_unit, true)
	_submit(engine, {"actor": 0, "type": "end_phase", "payload": {}})
	var trigger_action := {
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": attacker_id, "target_seat": 1}]},
	}
	_run_decision_probe("order_items", engine, trigger_action, [], results, errors)


static func _probe_for_each_ast(results: Dictionary, errors: Array) -> void:
	var directive := _directive_runtime(
		[
			{
				"op": "for_each",
				"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
				"body": [{"op": "gain_life", "amount": 1}],
			}
		],
		"decision_probe_for_each"
	)
	var engine = _engine([directive])
	_spawn(engine, 0, _unit_runtime("decision_probe_own_unit"), true)
	var life_before := int(engine.state.get_player(0).get("life", 0))
	var play_result := _submit(engine, _play_directive(engine, "decision_probe_for_each"))
	var ok: bool = bool(play_result.get("ok", false)) and engine.state.pending_decisions.is_empty()
	var life_after := int(engine.state.get_player(0).get("life", 0))
	if life_after <= life_before:
		ok = false
		errors.append({"probe": "for_each", "error": "NO_EFFECT"})
	results["for_each"] = {
		"ok": ok,
		"kind": "ast_node",
		"ast_nodes": ["for_each"],
		"life_delta": life_after - life_before,
	}
