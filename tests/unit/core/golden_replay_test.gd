extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")


func _config() -> Dictionary:
	return {
		"match_id": "golden",
		"seed": 42,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"leader_config":
				{
					"card_id": "ind_leader",
					"name": "Ind Leader",
					"kind": "leader",
					"factions": ["industry"],
					"cost": {"generic": 0, "pips": {}},
					"power": 1,
					"toughness": 2
				},
				"deck_config":
				[
					{
						"card_id": "ind_u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 2,
						"toughness": 2
					},
					{
						"card_id": "ind_u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "ind_u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "ind_u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "ind_u5",
						"name": "U5",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "ind_u6",
						"name": "U6",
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
						"card_id": "mil_u1",
						"name": "M1",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "mil_u2",
						"name": "M2",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "mil_u3",
						"name": "M3",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "mil_u4",
						"name": "M4",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "mil_u5",
						"name": "M5",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "mil_u6",
						"name": "M6",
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


func _run_script() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	var actions = [
		{"action_id": 1, "actor": 0, "type": "start_match", "payload": {}},
		{"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}},  # START->DRAW (skip)
		{"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}},  # DRAW->DEV
	]
	for a in actions:
		var r = e.submit_action(a)
		assert_true(r.get("ok", false), "script action failed: %s" % str(a))

	# process first card in hand, then deploy a free unit
	var p1 = e.state.get_player(0)
	var process_id = int(p1["zones"]["hand"][0])
	assert_true(
		(
			e
			. submit_action(
				{
					"action_id": 4,
					"actor": 0,
					"type": "process_card",
					"payload": {"instance_id": process_id, "resource_faction": "industry"}
				}
			)
			. get("ok", false)
		)
	)
	p1 = e.state.get_player(0)
	var deploy_id = int(p1["zones"]["hand"][0])
	assert_true(
		(
			e
			. submit_action(
				{
					"action_id": 5,
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": deploy_id, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)

	# advance to end turn and let P2 pass back
	var seq = 6
	# P1: DEV->COMBAT->POST_COMBAT_DEVELOPMENT->END, then P2:
	# START->DRAW->DEV->COMBAT->POST_COMBAT_DEVELOPMENT->END (9 advances).
	for _i in range(9):
		var actor = e.state.active_seat
		var r2 = e.submit_action({"action_id": seq, "actor": actor, "type": "end_phase", "payload": {}})
		assert_true(r2.get("ok", false), "advance failed at %d" % seq)
		seq += 1
	return e


func test_golden_replay_is_deterministic() -> void:
	var a = _run_script()
	var b = _run_script()
	assert_eq(a.state.state_hash(), b.state.state_hash(), "replay hash must match")
	assert_eq(
		JSON.stringify(GameStateScript.canonicalize(a.serialize())),
		JSON.stringify(GameStateScript.canonicalize(b.serialize())),
		"serialized replay must match"
	)


func test_golden_replay_expected_state() -> void:
	var e = _run_script()
	# P1 should have processed 1 and deployed 1 (both left hand), leader still in leader zone.
	var p1 = e.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	assert_eq(p1["zones"]["processing_zone"].size(), 1)
	assert_eq(p1["zones"]["battlefield"].size(), 1)
	assert_eq(p1["zones"]["leader_zone"].size(), 1)
	# After scripted sequence, game still active.
	assert_false(e.state.game_over)
	assert_eq(e.state.active_seat, 1)
	assert_eq(e.state.turn_number, 2)
	# Pin hash for golden replay.
	# Updated for M3 ability/trigger state fields (base stats, abilities, trigger queues).
	# Updated for renaming the discard pile zone to graveyard (designer directive P-15).
	# Updated for new core mechanics state fields (player shield/debt).
	# Updated for Exile zone + SCHEMA_VERSION 2 and neutral generic resource pool.
	# RESET-13 intentional migration: canonical events add turn_started (turn 1),
	# phase_started/ended, and permanent_entered_battlefield/card_played event
	# emissions through next_event_seq (game state otherwise unchanged).
	# 2026-12-28 intentional migration: six-phase turn adds Post-Combat Development
	# phase events/transitions (script extended by two advances) for the
	# simultaneous attack/block and Post-Combat Development directive.
	assert_eq(e.state.state_hash(), "14fb2c5a3e7f5dbb04d4a63af4c6a5c3021918d7066e2cf9e3c6b3df13074477")
