extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "combat",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": [],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": [],
			},
		],
	}


func _start() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	return e


func test_declare_attackers_rejects_summoning_sick_and_invalid_target() -> void:
	# Rule 6.1: attacker must be a ready, non-summoning-sick unit of the active player;
	# each attacker targets one living opponent (self is invalid).
	var engine = _start()
	var p1 = engine.state.get_player(0)
	# 950 is summoning sick; 951 is a normal ready unit.
	p1["zones"]["battlefield"] = [950, 951]
	engine.state.card_instances["950"] = {
		"instance_id": 950,
		"card_id": "sick",
		"name": "Sick",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": true,
		"damage": 0,
		"processed_faction": "",
	}
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "ok",
		"name": "Ok",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	# Advance to COMBAT.
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	# Summoning-sick attacker is rejected.
	var r1 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 950, "target_seat": 1}]},
			}
		)
	)
	assert_false(r1.get("ok", true), "summoning-sick attacker must be rejected: %s" % str(r1))
	assert_eq(str(r1.get("error", "")), "INVALID_ATTACKER", "expected INVALID_ATTACKER: %s" % str(r1))
	# Targeting self is rejected.
	var r2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 0}]},
			}
		)
	)
	assert_false(r2.get("ok", true), "self target must be rejected: %s" % str(r2))
	assert_eq(str(r2.get("error", "")), "INVALID_TARGET", "expected INVALID_TARGET: %s" % str(r2))
	# Rejected declarations must not commit the attackers.
	assert_true(bool(engine.state.card_instances["950"].get("ready", false)), "sick attacker must stay ready")
	assert_true(bool(engine.state.card_instances["951"].get("ready", false)), "valid attacker must stay ready")
	assert_false(
		bool(engine.state.card_instances["950"].get("committed", false)), "sick attacker must not be committed"
	)
	assert_false(
		bool(engine.state.card_instances["951"].get("committed", false)), "valid attacker must not be committed"
	)
	# A valid declaration still works afterwards.
	var r3 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 1}]},
			}
		)
	)
	assert_true(r3.get("ok", false), "valid declaration should succeed: %s" % str(r3))


func test_declare_attackers_rejects_foreign_controller_and_bad_target_seat() -> void:
	# Rule 6.1: attacker must belong to the acting (active) player; target must be a
	# valid living opponent seat.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	# 951 belongs to seat 0 (valid); 952 belongs to seat 1 (foreign to actor 0).
	p1["zones"]["battlefield"] = [951, 952]
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "ok",
		"name": "Ok",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	engine.state.card_instances["952"] = {
		"instance_id": 952,
		"card_id": "foreign",
		"name": "Foreign",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	# Advance to COMBAT.
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	# Foreign-controller attacker is rejected.
	var r1 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 952, "target_seat": 1}]},
			}
		)
	)
	assert_false(r1.get("ok", true), "foreign-controller attacker must be rejected: %s" % str(r1))
	assert_eq(str(r1.get("error", "")), "INVALID_ATTACKER", "expected INVALID_ATTACKER: %s" % str(r1))
	# Out-of-range target seat is rejected.
	var r2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 5}]},
			}
		)
	)
	assert_false(r2.get("ok", true), "out-of-range target must be rejected: %s" % str(r2))
	assert_eq(str(r2.get("error", "")), "INVALID_TARGET", "expected INVALID_TARGET: %s" % str(r2))
	# Rejected declarations must not commit the valid attacker.
	assert_true(bool(engine.state.card_instances["951"].get("ready", false)), "valid attacker must stay ready")
	assert_false(
		bool(engine.state.card_instances["951"].get("committed", false)), "valid attacker must not be committed"
	)


func test_declare_attackers_rejects_eliminated_target() -> void:
	# Rule 6.1: each attacker targets one living opponent.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	# 951 is a valid ready attacker; P2 is eliminated.
	p1["zones"]["battlefield"] = [951]
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "ok",
		"name": "Ok",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	engine.state.get_player(1)["status"] = 1  # ELIMINATED
	# Advance to COMBAT.
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	# Targeting the eliminated seat is rejected.
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 1}]},
			}
		)
	)
	assert_false(r.get("ok", true), "eliminated target must be rejected: %s" % str(r))
	assert_eq(str(r.get("error", "")), "INVALID_TARGET", "expected INVALID_TARGET: %s" % str(r))
	# The attacker must not be committed by a rejected declaration.
	assert_false(bool(engine.state.card_instances["951"].get("committed", false)), "attacker must not be committed")


func test_declare_attackers_cannot_be_withdrawn() -> void:
	# Rule 6.1: declared attackers are committed and cannot be withdrawn.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	# 951 is a valid ready attacker.
	p1["zones"]["battlefield"] = [951]
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "ok",
		"name": "Ok",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	# Advance to COMBAT.
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	# First declaration succeeds and commits the attacker.
	var first = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 1}]},
			}
		)
	)
	assert_true(first.get("ok", false), "first declaration should succeed: %s" % str(first))
	assert_false(bool(engine.state.card_instances["951"].get("ready", false)), "attacker must be committed")
	assert_true(bool(engine.state.card_instances["951"].get("committed", false)), "attacker must stay committed")
	assert_eq(str(engine.state.pending_decision.get("type", "")), "combat", "combat decision must be pending")
	# A second declaration while combat is pending is rejected.
	var second = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 1}]},
			}
		)
	)
	assert_false(second.get("ok", true), "duplicate declaration must be rejected: %s" % str(second))
	assert_eq(
		str(second.get("error", "")), "COMBAT_ALREADY_DECLARED", "expected COMBAT_ALREADY_DECLARED: %s" % str(second)
	)
