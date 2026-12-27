extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _config() -> Dictionary:
	return {
		"match_id": "op",
		"seed": 7,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "op_gain",
						"name": "OpGain",
						"kind": "operation",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"trigger": "turn_started",
						"may": false,
						"effects": [{"op": "gain_life", "amount": 2}],
					},
					{
						"card_id": "u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u4",
						"name": "U4",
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
					{"card_id": "m1", "name": "M1", "kind": "unit", "factions": ["military"]},
					{"card_id": "m2", "name": "M2", "kind": "unit", "factions": ["military"]},
					{"card_id": "m3", "name": "M3", "kind": "unit", "factions": ["military"]},
					{"card_id": "m4", "name": "M4", "kind": "unit", "factions": ["military"]},
					{"card_id": "m5", "name": "M5", "kind": "unit", "factions": ["military"]},
					{"card_id": "m6", "name": "M6", "kind": "unit", "factions": ["military"]},
				],
			},
		],
	}


func _find_hand(engine, seat: int, card_id: String) -> int:
	for idv in engine.state.get_player(seat)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == card_id:
			return int(idv)
	return -1


func test_operation_triggers_on_turn_started() -> void:
	var engine = GameEngineScript.create_match(_config())
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	# find operation in hand and set it
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})  # START->DRAW
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})  # DRAW->DEV
	var op_id = _find_hand(engine, 0, "op_gain")
	assert_true(op_id != -1)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	assert_true(engine.state.get_player(0)["zones"]["operation_zone"].has(op_id))

	# advance to P2 turn and back to P1 turn start
	var seq = 5
	for _i in range(8):  # DEV->COMBAT->END->START(P2)->DRAW->DEV->COMBAT->END->START(P1)
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1

	# back on P1 turn start; operation should have resolved
	var p1 = engine.state.get_player(0)
	assert_false(p1["zones"]["operation_zone"].has(op_id), "operation should be removed after resolve")
	assert_true(p1["zones"]["graveyard"].has(op_id), "operation should go to discard")
	assert_eq(int(p1["life"]), 32)


func test_operation_triggers_on_attacked() -> void:
	var config = {
		"match_id": "op2",
		"seed": 7,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u5",
						"name": "U5",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u6",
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
						"card_id": "op_guard",
						"name": "Guard",
						"kind": "operation",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"trigger": "attacked",
						"may": false,
						"effects": [{"op": "gain_life", "amount": 1}],
					},
					{"card_id": "m1", "name": "M1", "kind": "unit", "factions": ["military"]},
					{"card_id": "m2", "name": "M2", "kind": "unit", "factions": ["military"]},
					{"card_id": "m3", "name": "M3", "kind": "unit", "factions": ["military"]},
					{"card_id": "m4", "name": "M4", "kind": "unit", "factions": ["military"]},
					{"card_id": "m5", "name": "M5", "kind": "unit", "factions": ["military"]},
					{"card_id": "m6", "name": "M6", "kind": "unit", "factions": ["military"]},
				],
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var atk_id = int(engine.state.get_player(0)["zones"]["hand"][0])
	var deploy = {"action_id": 4, "actor": 0, "type": "deploy_unit", "payload": {"instance_id": atk_id, "payment": {}}}
	assert_true(engine.submit_action(deploy).get("ok", false))
	assert_true(engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 8, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 9, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 1, "op_guard")
	assert_true(op_id != -1)
	var set_op = {
		"action_id": 10, "actor": 1, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}
	}
	assert_true(engine.submit_action(set_op).get("ok", false))
	assert_true(
		engine.submit_action({"action_id": 11, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 12, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 13, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 14, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 15, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 16, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	var life_before = int(engine.state.get_player(1)["life"])
	var atk = {
		"action_id": 17,
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": atk_id, "target_seat": 1}]}
	}
	var r = engine.submit_action(atk)
	assert_true(r.get("ok", false), "attack should declare: %s" % str(r))
	var p2 = engine.state.get_player(1)
	assert_eq(int(p2["life"]), life_before + 1)
	assert_false(p2["zones"]["operation_zone"].has(op_id))
	assert_true(p2["zones"]["graveyard"].has(op_id))


func test_operation_auto_resolves_even_if_marked_may() -> void:
	# Designer clarification 2026-12-26: operations auto-trigger/resolve (no may/decline).
	var config = _config()
	config["players"][0]["deck_config"][0]["may"] = true
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_gain")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 5
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	# No pending prompt; auto-resolved.
	assert_true(engine.state.pending_decision.is_empty())
	var p1 = engine.state.get_player(0)
	assert_false(p1["zones"]["operation_zone"].has(op_id))
	assert_true(p1["zones"]["graveyard"].has(op_id))
	assert_eq(int(p1["life"]), 32)


func test_targeted_operation_auto_triggers_but_requires_target_choice() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "op_zap",
		"name": "Zap",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": true,
		"effects": [{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_zap")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 5
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	# Auto-triggered but needs target selection (no may/decline).
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	assert_false(bool(engine.state.pending_decision.get("may", true)))
	var legal = LegalActionsScript.list_legal_actions(engine)
	for a in legal:
		assert_ne(str((a as Dictionary).get("type", "")), "decline_operation")
	var rr = engine.submit_action(
		{"action_id": seq, "actor": 0, "type": "resolve_operation", "payload": {"targets": [{"seat": 1}]}}
	)
	assert_true(rr.get("ok", false), "resolve should work: %s" % str(rr))
	assert_eq(int(engine.state.get_player(1)["life"]), 28)


func test_decline_operation_is_rejected() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "op_zap",
		"name": "Zap",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": true,
		"effects": [{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_zap")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 5
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	var decline = engine.submit_action({"action_id": seq, "actor": 0, "type": "decline_operation", "payload": {}})
	assert_false(decline.get("ok", true), "decline must be rejected (operations auto-resolve)")
	assert_eq(str(decline.get("error", "")), "INVALID_ACTION")


func test_multiple_operations_prompt_for_player_order_and_resolve_chosen_first() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0]["may"] = true
	config["players"][0]["deck_config"][1] = {
		"card_id": "op_gain_b",
		"name": "OpGainB",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": true,
		"effects": [{"op": "gain_life", "amount": 1}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_a = _find_hand(engine, 0, "op_gain")
	var op_b = _find_hand(engine, 0, "op_gain_b")
	assert_true(op_a != -1 and op_b != -1)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_a, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 5, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_b, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 6
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	# Two triggers controlled by P1 now require a player-chosen order.
	assert_eq(str(engine.state.pending_decision.get("type", "")), "trigger_order")
	assert_eq(int(engine.state.pending_decision.get("seat", -1)), 0)
	var triggers: Array = engine.state.pending_decision.get("triggers", [])
	assert_eq(triggers.size(), 2)
	var p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["operation_zone"].has(op_a), "operations wait for the order choice")
	assert_true(p1["zones"]["operation_zone"].has(op_b))
	var chosen_index := -1
	for raw_trigger in triggers:
		if int((raw_trigger as Dictionary).get("source_instance_id", -1)) == op_b:
			chosen_index = int((raw_trigger as Dictionary).get("index", -1))
	assert_true(chosen_index > 0, "second operation should be the second candidate")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	assert_eq(legal.size(), 2, "one order action per pending trigger")
	for raw_action in legal:
		assert_eq(str((raw_action as Dictionary).get("type", "")), "order_triggers")
	# Wrong actor and malformed order are rejected without mutation.
	var hash_before: String = engine.state.state_hash()
	var wrong_actor: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "order_triggers",
				"payload": {"trigger_index": chosen_index},
			}
		)
	)
	assert_false(wrong_actor.get("ok", true))
	assert_eq(str(wrong_actor.get("error", "")), "NOT_DECISION_CONTROLLER")
	assert_eq(engine.state.state_hash(), hash_before)
	var bad_index: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "order_triggers",
				"payload": {"trigger_index": "not-an-index"},
			}
		)
	)
	assert_false(bad_index.get("ok", true))
	assert_eq(str(bad_index.get("error", "")), "INVALID_TRIGGER_ORDER")
	assert_eq(engine.state.state_hash(), hash_before)
	# Choose op_b first; op_a then auto-resolves as the only remaining trigger.
	var choose: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "order_triggers",
				"payload": {"trigger_index": chosen_index},
			}
		)
	)
	assert_true(choose.get("ok", false), "valid order should resolve: %s" % str(choose))
	assert_true(engine.state.pending_decision.is_empty())
	assert_false(p1["zones"]["operation_zone"].has(op_a))
	assert_false(p1["zones"]["operation_zone"].has(op_b))
	assert_true(p1["zones"]["graveyard"].has(op_a))
	assert_true(p1["zones"]["graveyard"].has(op_b))
	assert_eq(int(p1["life"]), 33)
	var resolved_ids: Array = []
	for ev in choose.get("events", []):
		if str((ev as Dictionary).get("type", "")) == "operation_resolved":
			resolved_ids.append(int((ev as Dictionary).get("payload", {}).get("instance_id", -1)))
	assert_eq(resolved_ids, [op_b, op_a], "chosen trigger should resolve first")


func test_targeted_operation_with_no_legal_targets_is_consumed() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "op_snipe",
		"name": "Snipe",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": true,
		"effects": [{"op": "destroy_permanent", "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_snipe")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 5
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	# No legal targets => trigger attempt consumed, moved to discard (Rule 9.3).
	assert_true(engine.state.pending_decision.is_empty())
	var p1 = engine.state.get_player(0)
	assert_false(p1["zones"]["operation_zone"].has(op_id))
	assert_true(p1["zones"]["graveyard"].has(op_id))


func test_non_may_targeted_operation_requires_target_choice() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "op_snipe",
		"name": "Snipe",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": false,
		"effects": [{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_snipe")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 5
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	# Non-may but targeted => must choose target (even if only one).
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	assert_false(bool(engine.state.pending_decision.get("may", true)))
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var has_decline := false
	var resolve_actions: Array = []
	for a in legal:
		if str(a.get("type", "")) == "decline_operation":
			has_decline = true
		if str(a.get("type", "")) == "resolve_operation":
			resolve_actions.append(a)
	assert_false(has_decline)
	assert_eq(resolve_actions.size(), 1)
	var payload: Dictionary = resolve_actions[0].get("payload", {})
	var targets: Array = payload.get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(int(targets[0].get("seat", -1)), 1)
	# Decline should be rejected.
	var decline = engine.submit_action({"action_id": seq, "actor": 0, "type": "decline_operation", "payload": {}})
	assert_false(decline.get("ok", true))
	assert_eq(str(decline.get("error", "")), "INVALID_ACTION")
	# Resolve with chosen target works.
	var rr = engine.submit_action(
		{"action_id": seq, "actor": 0, "type": "resolve_operation", "payload": {"targets": [{"seat": 1}]}}
	)
	assert_true(rr.get("ok", false), "resolve should work: %s" % str(rr))
	assert_true(engine.state.pending_decision.is_empty())
	assert_eq(int(engine.state.get_player(1)["life"]), 28)


func test_may_operation_with_mixed_effects_targets_correct_index() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "op_mix",
		"name": "Mix",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": true,
		"effects":
		[
			{"op": "gain_life", "amount": 1},
			{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_mix")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var seq = 5
	for _i in range(8):
		var actor = engine.state.active_seat
		var r = engine.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r.get("ok", false), "step %d failed: %s" % [seq, str(r)])
		seq += 1
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var resolve_actions: Array = []
	for a in legal:
		if str(a.get("type", "")) == "resolve_operation":
			resolve_actions.append(a)
	assert_eq(resolve_actions.size(), 1)
	var targets: Array = resolve_actions[0].get("payload", {}).get("targets", [])
	assert_eq(targets.size(), 2)
	assert_true((targets[0] as Dictionary).is_empty())
	assert_eq(int((targets[1] as Dictionary).get("seat", -1)), 1)
	var life_before = int(engine.state.get_player(0)["life"])
	var rr = engine.submit_action(
		{"action_id": seq, "actor": 0, "type": "resolve_operation", "payload": {"targets": targets}}
	)
	assert_true(rr.get("ok", false), "resolve should work: %s" % str(rr))
	assert_eq(int(engine.state.get_player(0)["life"]), life_before + 1)
	assert_eq(int(engine.state.get_player(1)["life"]), 28)


func test_operation_triggers_on_turn_ended() -> void:
	# Rule 9.2: a set Operation with trigger "turn_ended" automatically resolves
	# when its controller enters the End Phase.
	var config = _config()
	config["players"][0]["deck_config"][0]["trigger"] = "turn_ended"
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id = _find_hand(engine, 0, "op_gain")
	assert_true(op_id != -1, "Operation should be in opening hand")
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
			)
			. get("ok", false)
		)
	)
	var p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["operation_zone"].has(op_id))
	assert_eq(int(p1["life"]), 30, "setting must not resolve the Operation")
	# DEV -> COMBAT
	assert_true(engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# COMBAT -> END triggers turn_ended on P1's operation.
	var end_r = engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(end_r.get("ok", false), "entering END should succeed: %s" % str(end_r))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["life"]), 32, "turn_ended Operation should apply its gain_life effect")
	assert_false(p1["zones"]["operation_zone"].has(op_id), "resolved Operation leaves Operation Zone")
	assert_true(p1["zones"]["graveyard"].has(op_id), "resolved Operation goes to discard")
	var card: Dictionary = engine.state.card_instances[str(op_id)]
	assert_true(bool(card.get("face_up", false)), "resolved Operation is now face-up")
	var resolved := false
	for ev in end_r.get("events", []):
		if (
			str(ev.get("type", "")) == "operation_resolved"
			and int(ev.get("payload", {}).get("instance_id", -1)) == op_id
		):
			resolved = true
			assert_eq(str(ev.get("payload", {}).get("trigger", "")), "turn_ended")
	assert_true(resolved, "operation_resolved event should reference the turn_ended trigger")
