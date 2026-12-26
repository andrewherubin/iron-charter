extends "res://tests/framework/test_case.gd"
## Regression: combat cleanup must not destroy non-unit/non-leader permanents
## (infrastructure has no combat toughness and must survive combat resolution).

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	var p1_deck: Array = []
	var p2_deck: Array = []
	for i in range(8):
		p1_deck.append({"card_id": "ind_u%d" % i, "name": "U%d" % i, "kind": "unit", "factions": ["industry"]})
		p2_deck.append({"card_id": "mil_u%d" % i, "name": "M%d" % i, "kind": "unit", "factions": ["military"]})
	return {
		"match_id": "combat_infra_survival",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func _card(instance_id: int, card_id: String, kind: String, seat: int) -> Dictionary:
	return {
		"instance_id": instance_id,
		"card_id": card_id,
		"name": card_id,
		"kind": kind,
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2 if kind == "unit" else 0,
		"toughness": 2 if kind == "unit" else 0,
		"base_power": 2 if kind == "unit" else 0,
		"base_toughness": 2 if kind == "unit" else 0,
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"abilities": [],
		"abilities_used": {},
		"effects": [],
		"trigger": "",
		"may": false,
	}


func test_combat_cleanup_leaves_infrastructure_on_battlefield() -> void:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [901, 902]
	engine.state.card_instances["901"] = _card(901, "attacker", "unit", 0)
	engine.state.card_instances["902"] = _card(902, "factory", "infrastructure", 0)
	engine.state.card_instances["901"]["zone"] = "battlefield"
	engine.state.card_instances["902"]["zone"] = "battlefield"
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
	var resolve := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 901, "target_seat": 1}]},
			}
		)
	)
	assert_true(resolve.get("ok", false), "declare attackers should succeed: %s" % str(resolve))
	var skip := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 1, "type": "skip_blocks", "payload": {}}
	)
	assert_true(skip.get("ok", false), "skip blocks should succeed: %s" % str(skip))
	var combat := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
	)
	assert_true(combat.get("ok", false), "resolve combat should succeed: %s" % str(combat))
	assert_true(p1["zones"]["battlefield"].has(902), "infrastructure must survive combat cleanup")
	assert_false(p1["zones"]["discard_pile"].has(902), "infrastructure must not be discarded by combat cleanup")
	assert_eq(int(p2["life"]), 28, "unblocked attacker should deal 2 damage to opponent")
