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
		"match_id": "blocker_order",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func _unit_instance(instance_id: int, power: int, toughness: int, seat: int, card_id: String) -> Dictionary:
	return {
		"instance_id": instance_id,
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}


func _prepare_blocked_combat() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [951]
	p2["zones"]["battlefield"] = [952, 953]
	# Attacker 2/5; blockers A 1/1 (952) and B 1/2 (953).
	engine.state.card_instances["951"] = _unit_instance(951, 2, 5, 0, "att")
	engine.state.card_instances["952"] = _unit_instance(952, 1, 1, 1, "blk_a")
	engine.state.card_instances["953"] = _unit_instance(953, 1, 2, 1, "blk_b")
	# START -> DRAW -> DEV -> COMBAT
	for _i in range(3):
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
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": 951, "target_seat": 1}]},
				}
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
					"actor": 1,
					"type": "assign_blockers",
					"payload":
					{
						"assignments":
						[
							{"blocker_instance_id": 952, "attacker_instance_id": 951},
							{"blocker_instance_id": 953, "attacker_instance_id": 951},
						]
					},
				}
			)
			. get("ok", false)
		)
	)
	return engine


func _setup_blocked_combat(order: Array) -> GameEngineScript:
	var engine = _prepare_blocked_combat()
	var payload: Dictionary = {}
	if not order.is_empty():
		payload = {"attacker_orders": {"951": order}}
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "resolve_combat",
					"payload": payload,
				}
			)
			. get("ok", false)
		)
	)
	return engine


func test_attacker_damage_follows_declared_blocker_order_a_then_b() -> void:
	# Rule 6.4: lethal-before-next in declared order; excess to last blocker only.
	# Order A(1/1) then B(1/2): 1 lethal to A (dies), 1 to B (survives with 1 damage).
	var engine = _setup_blocked_combat([952, 953])
	var p2 = engine.state.get_player(1)
	assert_true(p2["zones"]["graveyard"].has(952), "blocker A should die first")
	assert_false(p2["zones"]["graveyard"].has(953), "blocker B should survive")
	assert_true(p2["zones"]["battlefield"].has(953), "blocker B should remain on battlefield")
	assert_eq(int(engine.state.card_instances["953"].get("damage", -1)), 1, "blocker B should have 1 damage")
	# Both blockers deal power back simultaneously: attacker 2/5 survives with 2 damage.
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(951), "attacker should survive")
	assert_eq(int(engine.state.card_instances["951"].get("damage", -1)), 2, "attacker takes both blockers' power")


func test_attacker_damage_follows_declared_blocker_order_b_then_a() -> void:
	# Order B(1/2) then A(1/1): 2 lethal to B (dies), A receives 0 and survives unharmed.
	var engine = _setup_blocked_combat([953, 952])
	var p2 = engine.state.get_player(1)
	assert_true(p2["zones"]["graveyard"].has(953), "blocker B should die when ordered first")
	assert_false(p2["zones"]["graveyard"].has(952), "blocker A should survive when ordered second")
	assert_true(p2["zones"]["battlefield"].has(952), "blocker A should remain on battlefield")
	assert_eq(int(engine.state.card_instances["952"].get("damage", -1)), 0, "blocker A should have 0 damage")
	# Both blockers still deal power back simultaneously.
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(951), "attacker should survive")
	assert_eq(int(engine.state.card_instances["951"].get("damage", -1)), 2, "attacker takes both blockers' power")


func test_resolve_combat_rejects_invalid_attacker_orders_without_mutation() -> void:
	var invalid_payloads: Array = [
		{"attacker_orders": "not-a-map"},
		{"attacker_orders": {"951": "not-a-list"}},
		{"attacker_orders": {"951": [952]}},
		{"attacker_orders": {"951": [952, 952]}},
		{"attacker_orders": {"951": [952, 999]}},
		{"attacker_orders": {"951": [952, 953, 952]}},
		{"attacker_orders": {"999": [952, 953]}},
		{"attacker_orders": {"not-an-id": [952, 953]}},
		{"attacker_orders": {"951": ["952", 953]}},
		{"attacker_orders": {"951": [952, 953.5]}},
	]
	var expected_orders := {"attacker_orders": {"951": [952, 953]}}
	for payload in invalid_payloads:
		var engine = _prepare_blocked_combat()
		var hash_before: String = engine.state.state_hash()
		var res: Dictionary = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "resolve_combat",
					"payload": payload,
				}
			)
		)
		assert_false(res.get("ok", true), "invalid order should be rejected: %s" % str(payload))
		assert_eq(str(res.get("error", "")), "INVALID_ATTACKER_ORDER")
		assert_eq(engine.state.state_hash(), hash_before, "rejected order must not mutate state")
		assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve")
	# Sanity: same pending state accepts the canonical complete order.
	var engine_ok = _prepare_blocked_combat()
	var ok_res: Dictionary = (
		engine_ok
		. submit_action(
			{
				"action_id": int(engine_ok.state.next_action_id),
				"actor": 0,
				"type": "resolve_combat",
				"payload": expected_orders,
			}
		)
	)
	assert_true(ok_res.get("ok", false), "complete valid order should resolve combat: %s" % str(ok_res))
