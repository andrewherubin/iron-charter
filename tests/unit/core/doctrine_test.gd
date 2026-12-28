extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "doc",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"doctrine_id": "ind_doc",
				"doctrine_config":
				{"id": "ind_doc", "cost": {"generic": 0, "pips": {}}, "effects": [{"op": "gain_life", "amount": 1}]},
				"deck_config":
				[
					{"card_id": "u1", "name": "U1", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u2", "name": "U2", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u3", "name": "U3", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u4", "name": "U4", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u5", "name": "U5", "kind": "unit", "factions": ["industry"]},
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
				],
			},
		],
	}


func _start_to_dev() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	return e


func test_activate_doctrine_once_per_turn() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var life_before = int(p1["life"])
	var r = engine.submit_action({"action_id": 4, "actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}})
	assert_true(r.get("ok", false), "doctrine should activate: %s" % str(r))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["life"]), life_before + 1)
	assert_true(bool(p1["turn"]["doctrine_activated"]))

	var r2 = engine.submit_action({"action_id": 5, "actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}})
	assert_false(r2.get("ok", true))
	assert_eq(str(r2.get("error", "")), "DOCTRINE_ALREADY_USED")


func test_doctrine_and_processing_allowances_are_independent() -> void:
	# Rule 8.3: Doctrine activation and Processing do not share a once-per-turn allowance.
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var hand_id = int(p1["zones"]["hand"][0])
	var life_before = int(p1["life"])
	var cap_before = int(p1["resources"]["industry"]["capacity"])
	var proc = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": hand_id}}
	)
	assert_true(proc.get("ok", false), "process should succeed: %s" % str(proc))
	var doc = engine.submit_action(
		{"action_id": 5, "actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}}
	)
	assert_true(doc.get("ok", false), "doctrine should still activate after processing: %s" % str(doc))
	p1 = engine.state.get_player(0)
	assert_true(bool(p1["turn"]["has_processed"]))
	assert_true(bool(p1["turn"]["doctrine_activated"]))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), cap_before + 1)
	assert_eq(int(p1["life"]), life_before + 1)
	# Each individual allowance is still once per turn.
	var proc2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": hand_id},
			}
		)
	)
	assert_false(proc2.get("ok", true), "second process must be rejected")
	assert_eq(str(proc2.get("error", "")), "PROCESS_ALREADY_USED")
	var doc2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_false(doc2.get("ok", true), "second doctrine must be rejected")
	assert_eq(str(doc2.get("error", "")), "DOCTRINE_ALREADY_USED")


func _config_with_doctrine(cost: Dictionary, deck_size: int) -> Dictionary:
	var p1_deck: Array = []
	for i in range(deck_size):
		p1_deck.append({"card_id": "ind_u%d" % i, "name": "U%d" % i, "kind": "unit", "factions": ["industry"]})
	var p2_deck: Array = []
	for i in range(deck_size):
		p2_deck.append({"card_id": "mil_u%d" % i, "name": "M%d" % i, "kind": "unit", "factions": ["military"]})
	return {
		"match_id": "doctrine_gating",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"doctrine_id": "ind_doc",
				"doctrine_config":
				{
					"id": "ind_doc",
					"cost": cost,
					"effects": [{"op": "gain_life", "amount": 1}],
				},
				"deck_config": p1_deck,
			},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func test_doctrine_activation_rejections_do_not_mutate_state() -> void:
	# Rule 8.2: Doctrine activates only during owner's Development, with payment.
	var engine = GameEngineScript.create_match(_config_with_doctrine({"generic": 1, "pips": {}}, 8))
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# Wrong phase (START).
	var hash_before = engine.state.state_hash()
	var r_phase = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {"industry": 1}},
			}
		)
	)
	assert_false(r_phase.get("ok", true))
	assert_eq(str(r_phase.get("error", "")), "WRONG_PHASE")
	assert_eq(engine.state.state_hash(), hash_before, "WRONG_PHASE must not mutate state")
	# Advance to DEVELOPMENT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# Wrong actor.
	hash_before = engine.state.state_hash()
	var r_actor = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_false(r_actor.get("ok", true))
	assert_eq(str(r_actor.get("error", "")), "NOT_ACTIVE_PLAYER")
	assert_eq(engine.state.state_hash(), hash_before, "wrong actor must not mutate state")
	# Insufficient payment.
	hash_before = engine.state.state_hash()
	var r_pay = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_false(r_pay.get("ok", true))
	assert_eq(str(r_pay.get("error", "")), "INSUFFICIENT_RESOURCES")
	assert_eq(engine.state.state_hash(), hash_before, "insufficient payment must not mutate state")
	assert_false(bool(engine.state.get_player(0)["turn"]["doctrine_activated"]))
	# Correct payment succeeds.
	var life_before = int(engine.state.get_player(0)["life"])
	var r_ok = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {"industry": 1}},
			}
		)
	)
	assert_true(r_ok.get("ok", false), "paid activation should succeed: %s" % str(r_ok))
	assert_eq(int(engine.state.get_player(0)["life"]), life_before + 1)
	assert_true(bool(engine.state.get_player(0)["turn"]["doctrine_activated"]))
	assert_eq(int(engine.state.get_player(0)["resources"]["industry"]["available"]), 0, "cost should be paid")


func test_doctrine_activation_rejected_when_not_configured() -> void:
	# Rule 8.2: a player without a configured Doctrine cannot activate one.
	var config = _config_with_doctrine({}, 8)
	config["players"][0].erase("doctrine_id")
	config["players"][0].erase("doctrine_config")
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var hash_before = engine.state.state_hash()
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_false(r.get("ok", true), "activation without Doctrine must be rejected: %s" % str(r))
	assert_eq(str(r.get("error", "")), "DOCTRINE_NOT_AVAILABLE")
	assert_eq(engine.state.state_hash(), hash_before, "rejected activation must not mutate state")


func test_doctrine_allowance_resets_at_next_own_start() -> void:
	# Rule 8.2: the once-per-turn Doctrine allowance resets at the owner's next Start.
	var engine = GameEngineScript.create_match(_config_with_doctrine({"generic": 0, "pips": {}}, 8))
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var first = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_true(first.get("ok", false), "first activation should succeed: %s" % str(first))
	assert_eq(int(engine.state.get_player(0)["life"]), 31)
	# Finish P1 turn (DEV->COMBAT->POST-COMBAT DEV->END->P2 START) and pass P2's full turn.
	for _i in range(4):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	assert_eq(int(engine.state.active_seat), 1)
	for _i in range(6):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 1, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	assert_eq(int(engine.state.active_seat), 0, "turn should return to P1")
	assert_false(bool(engine.state.get_player(0)["turn"]["doctrine_activated"]), "allowance resets at Start")
	# P1 next turn: START -> DRAW -> DEV, activate again.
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
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	var second = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_true(second.get("ok", false), "second-turn activation should succeed: %s" % str(second))
	assert_eq(int(engine.state.get_player(0)["life"]), 32)
