extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _deck(faction: String) -> Array:
	var cards: Array = []
	for i in range(8):
		cards.append({"card_id": "%s_u%d" % [faction, i], "name": "U%d" % i, "kind": "unit", "factions": [faction]})
	return cards


func _team_config() -> Dictionary:
	return {
		"match_id": "team_combat",
		"seed": 1,
		"players":
		[
			{"name": "A1", "primary_faction": "industry", "team": "red", "deck_config": _deck("industry")},
			{"name": "B1", "primary_faction": "military", "team": "blue", "deck_config": _deck("military")},
			{"name": "A2", "primary_faction": "commerce", "team": "red", "deck_config": _deck("commerce")},
			{"name": "B2", "primary_faction": "government", "team": "blue", "deck_config": _deck("government")},
		],
	}


func _unit_instance(instance_id: int, power: int, toughness: int, seat: int, card_id: String) -> Dictionary:
	return {
		"instance_id": instance_id,
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": ["industry"],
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


func _start_to_combat() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_team_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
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
	return engine


func test_teammate_cannot_be_attack_target_and_legal_actions_exclude_teammate() -> void:
	# Rule 6.1: attackers target a living opponent; teammates are not legal targets.
	var engine = _start_to_combat()
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [951]
	engine.state.card_instances["951"] = _unit_instance(951, 2, 2, 0, "att")
	# LegalActions should only offer opposing seats (B1 = 1, B2 = 3).
	var offered_seats: Array = []
	for action in LegalActionsScript.list_legal_actions(engine):
		if str(action.get("type", "")) != "declare_attackers":
			continue
		for entry in action.get("payload", {}).get("attackers", []):
			offered_seats.append(int(entry.get("target_seat", -1)))
	offered_seats.sort()
	assert_eq(str(offered_seats), "[1, 3]", "only opposing seats should be offered as attack targets")
	# Declaring an attack on the teammate seat 2 is rejected without committing.
	var teammate_atk = (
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
	assert_false(teammate_atk.get("ok", true), "teammate attack must be rejected: %s" % str(teammate_atk))
	assert_eq(str(teammate_atk.get("error", "")), "INVALID_TARGET")
	var attacker: Dictionary = engine.state.card_instances["951"]
	assert_true(bool(attacker.get("ready", false)), "rejected attacker must stay ready")
	assert_false(bool(attacker.get("committed", false)), "rejected attacker must not commit")
	# Attacking an opponent succeeds.
	var opp_atk = (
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
	assert_true(opp_atk.get("ok", false), "opponent attack should succeed: %s" % str(opp_atk))
	assert_true(bool(attacker.get("committed", false)), "accepted attacker should commit")


func test_teammate_cannot_block_for_another_player() -> void:
	# Rule 6.3: only the defending player assigns blockers for attacks targeting them;
	# teammates cannot block for each other.
	var engine = _start_to_combat()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	var p3 = engine.state.get_player(2)
	var p4 = engine.state.get_player(3)
	p1["zones"]["battlefield"] = [951]
	p2["zones"]["battlefield"] = [952]
	p3["zones"]["battlefield"] = [953]
	p4["zones"]["battlefield"] = [954]
	engine.state.card_instances["951"] = _unit_instance(951, 2, 2, 0, "att")
	engine.state.card_instances["952"] = _unit_instance(952, 1, 2, 1, "b1")
	engine.state.card_instances["953"] = _unit_instance(953, 1, 2, 2, "a2")
	engine.state.card_instances["954"] = _unit_instance(954, 1, 2, 3, "b2")
	# P1 attacks B1 (seat 1).
	var atk = (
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
	assert_true(atk.get("ok", false), "attack should be declared: %s" % str(atk))
	# A2 (seat 2, attacker's teammate) may not block for B1.
	var a2_block = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 2,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 953, "attacker_instance_id": 951}]},
			}
		)
	)
	assert_false(a2_block.get("ok", true), "attacker's teammate must not block: %s" % str(a2_block))
	assert_eq(str(a2_block.get("error", "")), "INVALID_BLOCKER")
	# B2 (seat 3, defender's teammate) may not block for B1 either.
	var b2_block = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 3,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 954, "attacker_instance_id": 951}]},
			}
		)
	)
	assert_false(b2_block.get("ok", true), "defender's teammate must not block: %s" % str(b2_block))
	assert_eq(str(b2_block.get("error", "")), "INVALID_BLOCKER")
	# Rejected blockers stay ready and uncommitted.
	assert_true(bool(engine.state.card_instances["953"].get("ready", false)), "A2 unit stays ready")
	assert_false(bool(engine.state.card_instances["953"].get("committed", false)), "A2 unit stays uncommitted")
	assert_true(bool(engine.state.card_instances["954"].get("ready", false)), "B2 unit stays ready")
	assert_false(bool(engine.state.card_instances["954"].get("committed", false)), "B2 unit stays uncommitted")
	# The actual defending player B1 can block normally.
	var b1_block = (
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
	assert_true(b1_block.get("ok", false), "defending player's block should succeed: %s" % str(b1_block))
	assert_true(bool(engine.state.card_instances["952"].get("committed", false)), "B1 blocker should commit")
