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
		"match_id": "combat_damage",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func _start() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	return engine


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


func test_combat_damage_clears_at_end_and_does_not_persist() -> void:
	# Rule 6.6: damage clears at End Phase and does not persist across turns.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p1["zones"]["battlefield"] = [951]
	p2["zones"]["battlefield"] = [952]
	engine.state.card_instances["951"] = _unit_instance(951, 3, 3, 0, "att")
	engine.state.card_instances["952"] = _unit_instance(952, 1, 3, 1, "blk")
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
	# Declare attacker, assign blocker, resolve.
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
					"payload": {"assignments": [{"blocker_instance_id": 952, "attacker_instance_id": 951}]},
				}
			)
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
			)
			. get("ok", false)
		)
	)
	# Blocker (1/3) takes 3 lethal and dies; attacker (3/3) survives with 1 damage.
	assert_true(engine.state.get_player(1)["zones"]["graveyard"].has(952), "blocker should be destroyed")
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(951), "attacker should survive")
	assert_eq(int(engine.state.card_instances["951"].get("damage", -1)), 1, "attacker should have 1 damage")
	# COMBAT -> POST-COMBAT DEVELOPMENT keeps damage; END clears damage.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	assert_eq(
		int(engine.state.card_instances["951"].get("damage", -1)), 1, "damage persists in Post-Combat Development"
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
	assert_eq(engine.state.phase, GameStateScript.Phase.END)
	assert_eq(int(engine.state.card_instances["951"].get("damage", -1)), 0, "End Phase clears damage")
	# P1 ends their turn -> P2 START; P2 passes a full turn -> P1 START.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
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
	var attacker: Dictionary = engine.state.card_instances["951"]
	assert_eq(int(attacker.get("damage", -1)), 0, "damage must not persist across turns")
	assert_true(bool(attacker.get("ready", false)), "attacker should be ready on next turn")
	assert_false(bool(attacker.get("committed", true)), "attacker should not be committed on next turn")


func test_unblocked_overkill_damage_clamps_life_to_zero() -> void:
	# Rule 1.3: damage reduces life and life never drops below 0.
	var engine = _start()
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	p2["life"] = 2
	p1["zones"]["battlefield"] = [951]
	engine.state.card_instances["951"] = _unit_instance(951, 5, 5, 0, "big")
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
				{"action_id": int(engine.state.next_action_id), "actor": 1, "type": "skip_blocks", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
			)
			. get("ok", false)
		)
	)
	p2 = engine.state.get_player(1)
	assert_eq(int(p2["life"]), 0, "overkill damage must clamp life at 0")
	assert_eq(int(p2["status"]), 1, "player at 0 life should be eliminated")  # ELIMINATED
	assert_true(engine.state.game_over, "game should be over with only one living player")
	assert_eq(int(engine.state.winner_seat), 0, "P1 should win")
