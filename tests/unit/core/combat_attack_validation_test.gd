extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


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


func test_assign_blockers_rejects_foreign_blocker_and_unknown_attacker() -> void:
	# Rule 6.3: blocker must belong to the defending (assigning) player and must
	# match a declared attacker.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	# 951 is an attacker of seat 0; 952 is a unit of seat 1 (potential blocker).
	p1["zones"]["battlefield"] = [951]
	p2["zones"]["battlefield"] = [952]
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "att",
		"name": "Att",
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
		"card_id": "blk",
		"name": "Blocker",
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
	# Declare the attacker (targeting seat 1).
	var decl = (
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
	assert_true(decl.get("ok", false), "declaration should succeed: %s" % str(decl))
	# A blocker owned by another seat is rejected.
	var r1 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 951, "attacker_instance_id": 951}]},
			}
		)
	)
	assert_false(r1.get("ok", true), "foreign blocker must be rejected: %s" % str(r1))
	assert_eq(str(r1.get("error", "")), "INVALID_BLOCKER", "expected INVALID_BLOCKER: %s" % str(r1))
	# A blocker that does not match any declared attacker is rejected.
	var r2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 952, "attacker_instance_id": 999}]},
			}
		)
	)
	assert_false(r2.get("ok", true), "unknown attacker must be rejected: %s" % str(r2))
	assert_eq(str(r2.get("error", "")), "INVALID_ATTACKER", "expected INVALID_ATTACKER: %s" % str(r2))
	# The rejected assignments must not commit the blocker; the declared attacker
	# stays committed from its declaration.
	assert_true(bool(engine.state.card_instances["951"].get("committed", false)), "attacker stays committed")
	assert_true(bool(engine.state.card_instances["952"].get("ready", false)), "blocker must stay ready")
	assert_false(bool(engine.state.card_instances["952"].get("committed", false)), "blocker must not be committed")


func _config_ffa3() -> Dictionary:
	return {
		"match_id": "combat_ffa3",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": []},
			{"name": "P2", "primary_faction": "military", "deck_config": []},
			{"name": "P3", "primary_faction": "commerce", "deck_config": []},
		],
	}


func _start_ffa3() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config_ffa3())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	return e


func test_assign_blockers_cannot_block_attacker_targeting_another_seat() -> void:
	# Rule 6.3: a player may only block attackers targeting them.
	var engine = _start_ffa3()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	# 951 is P1's attacker; 952 is P2's potential blocker.
	p1["zones"]["battlefield"] = [951]
	p2["zones"]["battlefield"] = [952]
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "att",
		"name": "Att",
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
		"card_id": "blk",
		"name": "Blk",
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
	# P1's attacker targets P3 (seat 2), not P2.
	var decl = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 951, "target_seat": 2}]},
			}
		)
	)
	assert_true(decl.get("ok", false), "declaration should succeed: %s" % str(decl))
	# P2 cannot block an attacker that targets someone else.
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 952, "attacker_instance_id": 951}]},
			}
		)
	)
	assert_false(r.get("ok", true), "block must be rejected: %s" % str(r))
	assert_eq(str(r.get("error", "")), "INVALID_BLOCKER", "expected INVALID_BLOCKER: %s" % str(r))
	# Rejected block must not commit P2's blocker or advance combat past blocks.
	assert_true(bool(engine.state.card_instances["952"].get("ready", false)), "blocker must stay ready")
	assert_false(bool(engine.state.card_instances["952"].get("committed", false)), "blocker must not be committed")
	assert_eq(str(engine.state.pending_decision.get("step", "")), "blocks", "combat must remain in blocks step")


func test_infrastructure_cannot_attack_or_block() -> void:
	# Rules 6.1/6.3: only units and deployed Leaders may attack or block.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [960, 961]
	p2["zones"]["battlefield"] = [962, 963]
	var unit := {
		"instance_id": 960,
		"card_id": "u",
		"name": "Unit",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"base_power": 1,
		"base_toughness": 1,
		"abilities": [],
		"abilities_used": {},
		"owner_seat": 0,
		"controller_seat": 0,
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
	var infra := unit.duplicate(true)
	infra["instance_id"] = 961
	infra["card_id"] = "infra"
	infra["name"] = "Infra"
	infra["kind"] = "infrastructure"
	infra["power"] = 0
	infra["toughness"] = 0
	infra["base_power"] = 0
	infra["base_toughness"] = 0
	engine.state.card_instances["960"] = unit
	engine.state.card_instances["961"] = infra
	var p2_unit := unit.duplicate(true)
	p2_unit["instance_id"] = 962
	p2_unit["owner_seat"] = 1
	p2_unit["controller_seat"] = 1
	p2_unit["zone"] = "battlefield"
	p2_unit["ready"] = true
	p2_unit["committed"] = false
	var p2_infra := p2_unit.duplicate(true)
	p2_infra["instance_id"] = 963
	p2_infra["kind"] = "infrastructure"
	p2_infra["power"] = 0
	p2_infra["toughness"] = 0
	p2_infra["base_power"] = 0
	p2_infra["base_toughness"] = 0
	engine.state.card_instances["962"] = p2_unit
	engine.state.card_instances["963"] = p2_infra
	# Advance P1 to COMBAT.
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
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	for action in legal:
		if str(action.get("type", "")) != "declare_attackers":
			continue
		for attacker in action.get("payload", {}).get("attackers", []):
			assert_ne(int(attacker.get("instance_id", -1)), 961, "infrastructure must not be offered as attacker")
	var infra_attack = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 961, "target_seat": 1}]},
			}
		)
	)
	assert_false(infra_attack.get("ok", true), "infrastructure attack must be rejected")
	assert_eq(str(infra_attack.get("error", "")), "INVALID_ATTACKER")
	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 960, "target_seat": 1}]},
			}
		)
	)
	assert_true(atk.get("ok", false), "unit attack should succeed: %s" % str(atk))
	var infra_block = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 963, "attacker_instance_id": 960}]},
			}
		)
	)
	assert_false(infra_block.get("ok", true), "infrastructure block must be rejected")
	assert_eq(str(infra_block.get("error", "")), "INVALID_BLOCKER")
