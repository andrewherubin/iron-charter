extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "m2f",
		"seed": 11,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "infra1",
						"name": "Infra",
						"kind": "infrastructure",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "dir1",
						"name": "Dir",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "op1",
						"name": "Op",
						"kind": "operation",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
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
	e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})  # START->DRAW
	e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})  # DRAW->DEV
	return e


func _find_hand_card(engine, seat: int, kind: String) -> int:
	var p = engine.state.get_player(seat)
	for idv in p["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("kind", "")) == kind:
			return int(idv)
	return -1


func test_deploy_infrastructure_to_battlefield() -> void:
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "infrastructure")
	assert_true(iid != -1, "should have infrastructure in hand")
	var r = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "deploy_infrastructure", "payload": {"instance_id": iid, "payment": {}}}
	)
	assert_true(r.get("ok", false), "infra deploy should succeed: %s" % str(r))
	var p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["battlefield"].has(iid))
	assert_false(p1["zones"]["hand"].has(iid))
	var card = engine.state.card_instances[str(iid)]
	assert_true(bool(card.get("face_up", false)))
	assert_eq(str(card.get("zone", "")), "battlefield")


func test_play_directive_goes_to_discard() -> void:
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "directive")
	assert_true(iid != -1)
	var r = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "play_directive", "payload": {"instance_id": iid, "payment": {}}}
	)
	assert_true(r.get("ok", false), "directive should succeed: %s" % str(r))
	var p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["graveyard"].has(iid))
	assert_false(p1["zones"]["hand"].has(iid))


func test_graveyard_is_a_public_card_pile_in_player_view() -> void:
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "directive")
	assert_true(iid != -1)
	var r = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "play_directive", "payload": {"instance_id": iid, "payment": {}}}
	)
	assert_true(r.get("ok", false), "directive should succeed: %s" % str(r))
	var opp_view = engine.get_player_view(1)
	var p1_public: Dictionary = opp_view["players"][0]
	var grave: Dictionary = p1_public["zones"]["graveyard"]
	assert_eq(int(grave.get("count", 0)), 1)
	assert_false(p1_public["zones"].has("discard_pile"), "legacy discard zone name is gone")
	var shown: Dictionary = grave["cards"][0]
	assert_eq(str(shown.get("card_id", "")), "dir1")
	assert_eq(str(shown.get("zone", "")), "graveyard")
	assert_eq(str(shown.get("name", "")), "Dir")
	var own_view = engine.get_player_view(0)
	assert_eq(int(own_view["you"]["zones"]["graveyard"].get("count", 0)), 1)


func test_set_operation_face_down_and_hidden_from_opponent() -> void:
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "operation")
	assert_true(iid != -1)
	var r = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": iid, "payment": {}}}
	)
	assert_true(r.get("ok", false), "set operation should succeed: %s" % str(r))
	var p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["operation_zone"].has(iid))
	var card = engine.state.card_instances[str(iid)]
	assert_false(bool(card.get("face_up", true)))
	assert_eq(str(card.get("zone", "")), "operation_zone")
	# opponent view should not reveal identity
	var view = engine.get_player_view(1)
	var opp = view["players"][0]
	var ops = opp["zones"]["operation_zone"]
	assert_eq(int(ops.get("count", 0)), 1)
	var shown = ops.get("cards", [])[0]
	assert_true(bool(shown.get("face_down", false)), "opponent should see face-down marker")
	assert_false(shown.has("card_id"), "opponent must not see operation identity")


func test_deck_with_no_operations_is_fully_playable() -> void:
	# Rule 9.5: a deck with no Operations must remain fully playable.
	var config = {
		"match_id": "no_ops",
		"seed": 11,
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
						"card_id": "d1",
						"name": "D1",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects": [{"op": "gain_life", "amount": 1}]
					},
					{
						"card_id": "i1",
						"name": "I1",
						"kind": "infrastructure",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{
						"card_id": "m1",
						"name": "M1",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "m2",
						"name": "M2",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "m3",
						"name": "M3",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "m4",
						"name": "M4",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "m5",
						"name": "M5",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
				],
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# P1 START->DRAW->DEVELOPMENT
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

	var p1 = engine.state.get_player(0)
	# Process any card.
	var hand_id = int(p1["zones"]["hand"][0])
	var proc = engine.submit_action(
		{
			"action_id": int(engine.state.next_action_id),
			"actor": 0,
			"type": "process_card",
			"payload": {"instance_id": hand_id}
		}
	)
	assert_true(proc.get("ok", false), "process should work: %s" % str(proc))
	# Play a unit (find one in hand).
	p1 = engine.state.get_player(0)
	var unit_id := -1
	for raw_id in p1["zones"]["hand"]:
		var c: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(c.get("kind", "")) == "unit":
			unit_id = int(raw_id)
			break
	assert_true(unit_id != -1, "should have a unit in hand")
	var play = engine.submit_action(
		{
			"action_id": int(engine.state.next_action_id),
			"actor": 0,
			"type": "deploy_unit",
			"payload": {"instance_id": unit_id, "payment": {}}
		}
	)
	assert_true(play.get("ok", false), "deploy unit should work: %s" % str(play))
	# Advance through rest of turn without issues.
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
	assert_false(engine.state.game_over)


func test_set_operation_rejects_insufficient_payment_without_mutation() -> void:
	# Rule 9.1/3.3: setting an Operation requires paying its cost; rejection must not mutate.
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "operation")
	assert_true(iid != -1)
	# Give the Operation a non-zero cost and try to pay nothing.
	engine.state.card_instances[str(iid)]["cost"] = {"generic": 1, "pips": {"industry": 1}}
	var p1 = engine.state.get_player(0)
	var avail_before = int(p1["resources"]["industry"]["available"])
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "set_operation",
				"payload": {"instance_id": iid, "payment": {}},
			}
		)
	)
	assert_false(r.get("ok", true), "setting without payment must be rejected: %s" % str(r))
	assert_eq(str(r.get("error", "")), "INSUFFICIENT_RESOURCES")
	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["hand"].has(iid), "Operation must stay in hand")
	assert_false(p1["zones"]["operation_zone"].has(iid), "Operation must not enter Operation Zone")
	assert_eq(int(p1["resources"]["industry"]["available"]), avail_before, "resources must not change")
	assert_true(bool(engine.state.card_instances[str(iid)].get("face_up", false)) == false, "Operation stays face-down")


func test_set_operation_rejected_outside_development() -> void:
	# Rule 9.1: Operations are set only during the active player's Development Phase.
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "operation")
	assert_true(iid != -1)
	# DEV -> COMBAT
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
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "set_operation",
				"payload": {"instance_id": iid, "payment": {}},
			}
		)
	)
	assert_false(r.get("ok", true), "setting in COMBAT must be rejected: %s" % str(r))
	assert_eq(str(r.get("error", "")), "WRONG_PHASE")
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(iid), "Operation must stay in hand")
	assert_false(engine.state.get_player(0)["zones"]["operation_zone"].has(iid))


func test_setting_operation_does_not_resolve_it() -> void:
	# Rule 9.1: setting an Operation face-down is not resolving it.
	var engine = _start_to_dev()
	var iid = _find_hand_card(engine, 0, "operation")
	assert_true(iid != -1)
	engine.state.card_instances[str(iid)]["effects"] = [{"op": "gain_life", "amount": 1}]
	var life_before = int(engine.state.get_player(0)["life"])
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "set_operation",
				"payload": {"instance_id": iid, "payment": {}},
			}
		)
	)
	assert_true(r.get("ok", false), "set operation should succeed: %s" % str(r))
	assert_eq(int(engine.state.get_player(0)["life"]), life_before, "setting must not apply effects")
	var p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["operation_zone"].has(iid), "Operation should be set in Operation Zone")
	assert_false(p1["zones"]["graveyard"].has(iid), "set Operation must not be discarded yet")
	assert_false(bool(engine.state.card_instances[str(iid)].get("face_up", true)), "set Operation stays face-down")
