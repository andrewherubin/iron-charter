extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _config() -> Dictionary:
	return {
		"match_id": "m2b",
		"seed": 99,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{"card_id": "ind_a", "name": "A", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_b", "name": "B", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_c", "name": "C", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_d", "name": "D", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_e", "name": "E", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_f", "name": "F", "kind": "unit", "factions": ["industry"]},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{"card_id": "mil_a", "name": "A", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_b", "name": "B", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_c", "name": "C", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_d", "name": "D", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_e", "name": "E", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_f", "name": "F", "kind": "unit", "factions": ["military"]},
				],
			},
		],
	}


func _start() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_config())
	var res = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(res.get("ok", false), "start should succeed")
	return engine


func test_setup_draws_five_and_shuffles_deterministically() -> void:
	var a = GameEngineScript.create_match(_config())
	var b = GameEngineScript.create_match(_config())
	assert_eq(a.state.to_canonical_dict(), b.state.to_canonical_dict(), "setup should be deterministic")
	var p1 = a.state.get_player(0)
	assert_eq(p1["zones"]["hand"].size(), 5)
	assert_eq(p1["zones"]["deck"].size(), 1)
	assert_eq(p1["zones"]["leader_zone"].size(), 1)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)


func test_first_player_skips_first_draw_then_draws_normally() -> void:
	var engine = _start()
	# Turn 1: START -> DRAW should skip for first player
	var r = engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DRAW)
	var p1 = engine.state.get_player(0)
	assert_eq(p1["zones"]["hand"].size(), 5, "first player should not draw on first turn")
	# advance to P2 turn and confirm P2 draws
	# DRAW->DEV
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# DEV->COMBAT
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# COMBAT->END
	assert_true(engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# END->next turn (P2 START)
	assert_true(engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.active_seat, 1)
	# P2 START->DRAW should draw (not first player of match)
	assert_true(engine.submit_action({"action_id": 7, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false))
	var p2 = engine.state.get_player(1)
	assert_eq(p2["zones"]["hand"].size(), 6, "second player should draw on their first turn")


func test_process_card_moves_to_processing_and_increases_capacity() -> void:
	var engine = _start()
	# Move to DEVELOPMENT (START->DRAW skips draw, DRAW->DEVELOPMENT)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)

	var p1 = engine.state.get_player(0)
	var hand_before = p1["zones"]["hand"].size()
	var card_id = int(p1["zones"]["hand"][0])
	var result = (
		engine
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": card_id, "resource_faction": "industry"},
			}
		)
	)
	assert_true(result.get("ok", false), "process should succeed: %s" % str(result))
	p1 = engine.state.get_player(0)
	assert_eq(p1["zones"]["hand"].size(), hand_before - 1)
	assert_eq(p1["zones"]["processing_zone"].size(), 1)
	assert_true(p1["zones"]["processing_zone"].has(card_id))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	assert_eq(int(p1["resources"]["industry"]["available"]), 2)
	assert_true(bool(p1["turn"]["has_processed"]))
	var card = engine.state.card_instances[str(card_id)]
	assert_true(bool(card["face_up"]))
	assert_eq(str(card["processed_faction"]), "industry")

	# Cannot process again same turn
	var second = (
		engine
		. submit_action(
			{
				"action_id": 5,
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": int(p1["zones"]["hand"][0]), "resource_faction": "industry"},
			}
		)
	)
	assert_false(second.get("ok", true))
	assert_eq(str(second.get("error", "")), "PROCESS_ALREADY_USED")


func test_process_dual_faction_card_requires_choice() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dual_a", "name": "Dual A", "kind": "unit", "factions": ["industry", "military"]
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	# Find the dual card in hand.
	var dual_id := -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dual_a":
			dual_id = int(idv)
			break
	assert_true(dual_id != -1, "dual card should be in hand")

	# Missing choice rejected.
	var bad = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": dual_id}}
	)
	assert_false(bad.get("ok", true))
	assert_eq(str(bad.get("error", "")), "INVALID_PROCESS_CHOICE")

	# Invalid faction rejected.
	var bad2 = (
		engine
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": dual_id, "resource_faction": "commerce"},
			}
		)
	)
	assert_false(bad2.get("ok", true))
	assert_eq(str(bad2.get("error", "")), "INVALID_PROCESS_CHOICE")

	# Valid choice succeeds.
	var ok = (
		engine
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": dual_id, "resource_faction": "military"},
			}
		)
	)
	assert_true(ok.get("ok", false), "process should succeed: %s" % str(ok))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["military"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["military"]["available"]), 1)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "primary should remain unchanged")
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	var card = engine.state.card_instances[str(dual_id)]
	assert_eq(str(card.get("processed_faction", "")), "military")
	assert_true(bool(card.get("face_up", false)))


func test_empty_deck_draw_eliminates_player() -> void:
	var config = _config()
	# P2 gets exactly 5 cards: opening hand empties deck, next draw should eliminate.
	config["players"][1]["deck_config"] = [
		{"card_id": "m1", "name": "M1", "kind": "unit", "factions": ["military"]},
		{"card_id": "m2", "name": "M2", "kind": "unit", "factions": ["military"]},
		{"card_id": "m3", "name": "M3", "kind": "unit", "factions": ["military"]},
		{"card_id": "m4", "name": "M4", "kind": "unit", "factions": ["military"]},
		{"card_id": "m5", "name": "M5", "kind": "unit", "factions": ["military"]},
	]
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p2 = engine.state.get_player(1)
	assert_eq(p2["zones"]["deck"].size(), 0)

	# Advance to P2's first draw.
	var a2 = {"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}
	var a3 = {"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}
	var a4 = {"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}
	var a5 = {"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}
	var a6 = {"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}
	assert_true(engine.submit_action(a2).get("ok", false))
	assert_true(engine.submit_action(a3).get("ok", false))
	assert_true(engine.submit_action(a4).get("ok", false))
	assert_true(engine.submit_action(a5).get("ok", false))
	assert_true(engine.submit_action(a6).get("ok", false))
	assert_eq(engine.state.active_seat, 1)
	# P2 START->DRAW triggers empty-deck draw.
	var a7 = {"action_id": 7, "actor": 1, "type": "end_phase", "payload": {}}
	var r = engine.submit_action(a7)
	assert_true(r.get("ok", false), "action should be accepted: %s" % str(r))
	p2 = engine.state.get_player(1)
	assert_eq(int(p2["status"]), GameStateScript.PlayerStatus.ELIMINATED)
	assert_true(engine.state.game_over)
	assert_eq(engine.state.winner_seat, 0)
	assert_false(engine.state.is_draw)


func test_empty_deck_elimination_advances_turn_in_multiplayer() -> void:
	var config = {
		"match_id": "m2elim",
		"seed": 99,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{"card_id": "i1", "name": "I1", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i2", "name": "I2", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i3", "name": "I3", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i4", "name": "I4", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i5", "name": "I5", "kind": "unit", "factions": ["industry"]},
					{"card_id": "i6", "name": "I6", "kind": "unit", "factions": ["industry"]},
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
			{
				"name": "P3",
				"primary_faction": "commerce",
				"deck_config":
				[
					{"card_id": "c1", "name": "C1", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c2", "name": "C2", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c3", "name": "C3", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c4", "name": "C4", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c5", "name": "C5", "kind": "unit", "factions": ["commerce"]},
					{"card_id": "c6", "name": "C6", "kind": "unit", "factions": ["commerce"]},
				],
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var a2 = {"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}
	var a3 = {"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}
	var a4 = {"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}
	var a5 = {"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}
	var a6 = {"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}
	assert_true(engine.submit_action(a2).get("ok", false))
	assert_true(engine.submit_action(a3).get("ok", false))
	assert_true(engine.submit_action(a4).get("ok", false))
	assert_true(engine.submit_action(a5).get("ok", false))
	assert_true(engine.submit_action(a6).get("ok", false))
	assert_eq(engine.state.active_seat, 1)
	# P2 START->DRAW eliminates P2 (empty deck) and should advance to P3.
	var a7 = {"action_id": 7, "actor": 1, "type": "end_phase", "payload": {}}
	var r = engine.submit_action(a7)
	assert_true(r.get("ok", false), "action should be accepted: %s" % str(r))
	var p2 = engine.state.get_player(1)
	assert_eq(int(p2["status"]), GameStateScript.PlayerStatus.ELIMINATED)
	assert_false(engine.state.game_over)
	assert_eq(engine.state.active_seat, 2)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)


func test_elimination_clears_player_zones_and_resources() -> void:
	var config = _config()
	config["players"][1]["deck_config"] = [
		{"card_id": "m1", "name": "M1", "kind": "unit", "factions": ["military"]},
		{"card_id": "m2", "name": "M2", "kind": "unit", "factions": ["military"]},
		{"card_id": "m3", "name": "M3", "kind": "unit", "factions": ["military"]},
		{"card_id": "m4", "name": "M4", "kind": "unit", "factions": ["military"]},
		{"card_id": "m5", "name": "M5", "kind": "unit", "factions": ["military"]},
	]
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var a2 = {"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}
	var a3 = {"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}
	var a4 = {"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}
	var a5 = {"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}
	var a6 = {"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}
	assert_true(engine.submit_action(a2).get("ok", false))
	assert_true(engine.submit_action(a3).get("ok", false))
	assert_true(engine.submit_action(a4).get("ok", false))
	assert_true(engine.submit_action(a5).get("ok", false))
	assert_true(engine.submit_action(a6).get("ok", false))
	var a7 = {"action_id": 7, "actor": 1, "type": "end_phase", "payload": {}}
	assert_true(engine.submit_action(a7).get("ok", false))
	var p2 = engine.state.get_player(1)
	assert_eq(int(p2["status"]), GameStateScript.PlayerStatus.ELIMINATED)
	for z in GameStateScript.ZONE_NAMES:
		assert_eq((p2["zones"][z] as Array).size(), 0, "zone %s should be cleared" % z)
	for fid in GameStateScript.FACTION_IDS:
		assert_eq(int(p2["resources"][fid]["capacity"]), 0)
		assert_eq(int(p2["resources"][fid]["available"]), 0)


func test_processing_capacity_has_no_default_max() -> void:
	var config = _config()
	# Extra cards so P1 can process on 3 own turns.
	config["players"][0]["deck_config"].append(
		{"card_id": "ind_g", "name": "G", "kind": "unit", "factions": ["industry"]}
	)
	config["players"][0]["deck_config"].append(
		{"card_id": "ind_h", "name": "H", "kind": "unit", "factions": ["industry"]}
	)
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)

	# Turn 1 (P1): START -> DRAW(skip) -> DEVELOPMENT, process once.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	var c1 = int(p1["zones"]["hand"][0])
	var r1 = engine.submit_action({"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": c1}})
	assert_true(r1.get("ok", false), "first process should work: %s" % str(r1))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	# End P1 turn: DEV->COMBAT->END->next turn (P2 START)
	assert_true(engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(int(engine.state.active_seat), 1)

	# P2 turn: skip through.
	assert_true(engine.submit_action({"action_id": 8, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 9, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(
		engine.submit_action({"action_id": 10, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 11, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 12, "actor": 1, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_eq(int(engine.state.active_seat), 0)

	# Turn 2 (P1): process again.
	assert_true(
		engine.submit_action({"action_id": 13, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 14, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false)
	)
	p1 = engine.state.get_player(0)
	var c2 = int(p1["zones"]["hand"][0])
	var r2 = engine.submit_action({"action_id": 15, "actor": 0, "type": "process_card", "payload": {"instance_id": c2}})
	assert_true(r2.get("ok", false), "second process should work: %s" % str(r2))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 3, "capacity should keep increasing (no default max)")
	assert_eq(int(p1["zones"]["processing_zone"].size()), 2)


func test_processing_is_not_playing_card() -> void:
	# Rule 3.4: processing is not destroyed/sacrificed/playable; no battlefield entry.
	var config = _config()
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))

	var p1 = engine.state.get_player(0)
	var hand_id = int(p1["zones"]["hand"][0])
	var before_battlefield = p1["zones"]["battlefield"].duplicate()
	var res = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": hand_id}}
	)
	assert_true(res.get("ok", false), "process should work: %s" % str(res))

	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["processing_zone"].has(hand_id))
	assert_false(p1["zones"]["hand"].has(hand_id))
	assert_false(p1["zones"]["battlefield"].has(hand_id))
	assert_eq(p1["zones"]["battlefield"], before_battlefield, "processing must not add to battlefield")
	var card: Dictionary = engine.state.card_instances[str(hand_id)]
	assert_eq(str(card.get("zone", "")), "processing_zone")
	assert_true(bool(card.get("face_up", false)))

	# Processed card is no longer playable from hand.
	var play = engine.submit_action(
		{"action_id": 5, "actor": 0, "type": "deploy_unit", "payload": {"instance_id": hand_id, "payment": {}}}
	)
	assert_false(play.get("ok", true), "processed card must not be deployable")


func test_only_unit_cards_can_be_processed() -> void:
	var config := {
		"match_id": "unit_only_processing",
		"seed": 4,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{"card_id": "unit_a", "name": "Unit A", "kind": "unit", "factions": ["industry"]},
					{"card_id": "unit_b", "name": "Unit B", "kind": "unit", "factions": ["industry"]},
					{
						"card_id": "dir_a",
						"name": "Directive A",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects": [],
					},
					{
						"card_id": "infra_a",
						"name": "Infra A",
						"kind": "infrastructure",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
					},
					{
						"card_id": "op_a",
						"name": "Operation A",
						"kind": "operation",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"trigger": "attacked",
						"effects": [],
					},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{"card_id": "m1", "kind": "unit", "factions": ["military"]},
					{"card_id": "m2", "kind": "unit", "factions": ["military"]},
					{"card_id": "m3", "kind": "unit", "factions": ["military"]},
					{"card_id": "m4", "kind": "unit", "factions": ["military"]},
					{"card_id": "m5", "kind": "unit", "factions": ["military"]},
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
	var p1 = engine.state.get_player(0)
	var hand: Array = p1["zones"]["hand"]
	assert_eq(hand.size(), 5, "all five configured cards should be in opening hand")
	var by_kind := {}
	for raw_id in hand:
		var iid := int(raw_id)
		var card: Dictionary = engine.state.card_instances[str(iid)]
		var kind := str(card.get("kind", ""))
		if not by_kind.has(kind):
			by_kind[kind] = []
		(by_kind[kind] as Array).append(iid)
	assert_eq((by_kind.get("unit", []) as Array).size(), 2)
	assert_eq((by_kind.get("directive", []) as Array).size(), 1)
	assert_eq((by_kind.get("infrastructure", []) as Array).size(), 1)
	assert_eq((by_kind.get("operation", []) as Array).size(), 1)
	# Legal actions only offer processing for Unit cards.
	var process_instances: Array = []
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "process_card":
			process_instances.append(int((raw_action as Dictionary).get("payload", {}).get("instance_id", -1)))
	for iid in by_kind.get("unit", []) as Array:
		assert_true(process_instances.has(int(iid)), "unit should be processable")
	for kind in ["directive", "infrastructure", "operation"]:
		for iid in by_kind.get(kind, []) as Array:
			assert_false(process_instances.has(int(iid)), "%s must not be processable" % kind)
	# Direct processing attempts on non-Units are rejected without mutation.
	var hash_before = engine.state.state_hash()
	for kind in ["directive", "infrastructure", "operation"]:
		var bad_id := int((by_kind.get(kind, []) as Array)[0])
		var bad = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "process_card",
					"payload": {"instance_id": bad_id, "resource_faction": "industry"},
				}
			)
		)
		assert_false(bad.get("ok", true), "%s processing should be rejected" % kind)
		assert_eq(str(bad.get("error", "")), "CARD_NOT_PROCESSABLE")
	assert_eq(engine.state.state_hash(), hash_before, "rejected processing must not mutate state")
	p1 = engine.state.get_player(0)
	assert_false(bool(p1["turn"]["has_processed"]))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	# Units can still be processed normally.
	var unit_id := int((by_kind.get("unit", []) as Array)[0])
	var ok = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": unit_id, "resource_faction": "industry"},
			}
		)
	)
	assert_true(ok.get("ok", false), "unit processing should succeed: %s" % str(ok))
	assert_eq(int(engine.state.get_player(0)["resources"]["industry"]["capacity"]), 2)


func _pass_full_turn(engine: GameEngineScript, actor: int) -> void:
	for _i in range(5):
		var r = engine.submit_action(
			{"action_id": int(engine.state.next_action_id), "actor": actor, "type": "end_phase", "payload": {}}
		)
		assert_true(r.get("ok", false), "end_phase should succeed: %s" % str(r))


func test_resource_refresh_at_start_and_no_carry_over() -> void:
	# Rule 3.1: resources refresh at Start, spending does not reduce capacity,
	# and unspent resources never carry over/accumulate.
	var config = {
		"match_id": "refresh",
		"seed": 3,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "ind_u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {"industry": 1}},
					},
					{"card_id": "ind_u2", "name": "U2", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u3", "name": "U3", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u4", "name": "U4", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u5", "name": "U5", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u6", "name": "U6", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u7", "name": "U7", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u8", "name": "U8", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u9", "name": "U9", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_u10", "name": "U10", "kind": "unit", "factions": ["industry"]},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{"card_id": "mil_u1", "name": "M1", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u2", "name": "M2", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u3", "name": "M3", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u4", "name": "M4", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u5", "name": "M5", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u6", "name": "M6", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u7", "name": "M7", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u8", "name": "M8", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u9", "name": "M9", "kind": "unit", "factions": ["military"]},
					{"card_id": "mil_u10", "name": "M10", "kind": "unit", "factions": ["military"]},
				],
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	# START -> DRAW -> DEV
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# Deploy the 1-industry-pip unit to spend the resource.
	var deploy_id := -1
	for idv in p1["zones"]["hand"]:
		var c: Dictionary = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "ind_u1":
			deploy_id = int(idv)
			break
	if deploy_id == -1:
		deploy_id = int(p1["zones"]["hand"][0])
		engine.state.card_instances[str(deploy_id)]["cost"] = {"generic": 0, "pips": {"industry": 1}}
	var dep = (
		engine
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": deploy_id, "payment": {"industry": 1}},
			}
		)
	)
	assert_true(dep.get("ok", false), "deploy should succeed: %s" % str(dep))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["available"]), 0, "spending moves available to spent")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "spending must not reduce capacity")
	# Finish P1 turn: DEV -> COMBAT -> END -> P2 START.
	assert_true(engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(int(engine.state.active_seat), 1)
	# P1 does not refresh until P1's own Start.
	assert_eq(int(engine.state.get_player(0)["resources"]["industry"]["available"]), 0)
	# P2 takes a full turn without spending.
	_pass_full_turn(engine, 1)
	assert_eq(int(engine.state.active_seat), 0, "should return to P1")
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1, "available refreshes to capacity at Start")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "unspent resources must not raise capacity")
	# P1 takes a full turn without spending, then P2 does; P1 Start refreshes to capacity again.
	_pass_full_turn(engine, 0)
	assert_eq(int(engine.state.active_seat), 1, "should pass to P2")
	_pass_full_turn(engine, 1)
	assert_eq(int(engine.state.active_seat), 0, "should return to P1 again")
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "unspent resources must not carry over")
	assert_eq(int(p1["resources"]["industry"]["available"]), 1, "available stays equal to capacity")


func test_processing_persists_beyond_once_per_turn() -> void:
	# Rule 3.4: processing is once per turn, but the processed card remains in the
	# Processing Zone permanently and its capacity bonus persists across turns.
	var engine = _start()
	# P1 turn 1: START -> DRAW (skip) -> DEV
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	var first_id = int(p1["zones"]["hand"][0])
	var proc1 = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": first_id}}
	)
	assert_true(proc1.get("ok", false), "first process should succeed: %s" % str(proc1))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	var second_id = int(p1["zones"]["hand"][0])
	# Same turn second processing is rejected.
	var proc_same_turn = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": second_id},
			}
		)
	)
	assert_false(proc_same_turn.get("ok", true), "second process same turn must be rejected")
	assert_eq(str(proc_same_turn.get("error", "")), "PROCESS_ALREADY_USED")
	# Finish P1 turn (DEV -> COMBAT -> END -> P2 START) and P2's full turn.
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
	assert_eq(int(engine.state.active_seat), 1)
	_pass_full_turn(engine, 1)
	assert_eq(int(engine.state.active_seat), 0, "turn should return to P1")
	# P1 turn 2: the processed card is still in the Processing Zone; capacity persists.
	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["processing_zone"].has(first_id), "processed card must remain in Processing Zone")
	assert_false(p1["zones"]["hand"].has(first_id), "processed card must not return to hand")
	assert_false(p1["zones"]["battlefield"].has(first_id), "processed card must not enter battlefield")
	assert_false(p1["zones"]["discard_pile"].has(first_id), "processed card must not go to discard")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2, "capacity bonus should persist across turns")
	assert_false(bool(p1["turn"]["has_processed"]), "processing allowance resets each turn")
	# P1 turn 2: START -> DRAW -> DEV, then process a second card.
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
	var proc2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": second_id},
			}
		)
	)
	assert_true(proc2.get("ok", false), "processing on a later turn should succeed: %s" % str(proc2))
	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["processing_zone"].has(first_id), "first processed card still remains")
	assert_true(p1["zones"]["processing_zone"].has(second_id), "second processed card added")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 3, "capacity bonus stacks from both processed cards")


func test_resources_and_processing_zone_are_public_to_opponent_view() -> void:
	# Rule 3.5: resource capacity/available and Processing Zone contents are public.
	var engine = _start()
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	var proc_id = int(p1["zones"]["hand"][0])
	var proc_card: Dictionary = engine.state.card_instances[str(proc_id)]
	assert_true(
		(
			engine
			. submit_action({"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": proc_id}})
			. get("ok", false)
		)
	)
	var opp_view = engine.get_player_view(1)
	var p1_public: Dictionary = opp_view["players"][0]
	assert_eq(int(p1_public["resources"]["industry"]["capacity"]), 2, "opponent can see capacity")
	assert_eq(int(p1_public["resources"]["industry"]["available"]), 2, "opponent can see available")
	var processing: Dictionary = p1_public["zones"]["processing_zone"]
	assert_eq(int(processing.get("count", 0)), 1, "opponent can see Processing Zone count")
	var shown: Dictionary = processing["cards"][0]
	assert_eq(str(shown.get("card_id", "")), str(proc_card.get("card_id", "")), "card identity is public")
	assert_eq(str(shown.get("zone", "")), "processing_zone")
	assert_true(bool(shown.get("face_up", false)), "processed card is face-up public")
	assert_eq(str(shown.get("processed_faction", "")), "industry", "processed faction is public")
	# Opponent's hand remains redacted (regression guard while checking public zones).
	assert_false(p1_public["zones"]["hand"].has("cards"), "opponent hand must stay redacted")
	# The owner's own view also shows the processed card.
	var own_view = engine.get_player_view(0)
	var own_proc: Dictionary = own_view["you"]["zones"]["processing_zone"]
	assert_eq(int(own_proc.get("count", 0)), 1)
	assert_eq(str(own_proc["cards"][0].get("card_id", "")), str(proc_card.get("card_id", "")))


func test_processed_dual_faction_choice_persists_across_turns() -> void:
	# Rule 3.4: dual-faction processing choice is permanent; processed card stays in
	# the Processing Zone and is no longer playable/reprocessable from hand.
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dual_a",
		"name": "Dual A",
		"kind": "unit",
		"factions": ["industry", "military"],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	var dual_id := -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dual_a":
			dual_id = int(idv)
			break
	assert_true(dual_id != -1, "dual card should be in hand")
	var proc = (
		engine
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": dual_id, "resource_faction": "military"},
			}
		)
	)
	assert_true(proc.get("ok", false), "dual process should succeed: %s" % str(proc))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["military"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	# Finish P1 turn and pass P2's full turn: DEV->COMBAT->END->P2 START (3), then P2 full turn (5).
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
	assert_eq(int(engine.state.active_seat), 1)
	for _i in range(5):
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
	# P1 turn 2: START -> DRAW -> DEV.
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
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)
	p1 = engine.state.get_player(0)
	var card: Dictionary = engine.state.card_instances[str(dual_id)]
	assert_true(p1["zones"]["processing_zone"].has(dual_id), "processed dual card stays in Processing Zone")
	assert_false(p1["zones"]["hand"].has(dual_id), "processed card must not return to hand")
	assert_eq(str(card.get("processed_faction", "")), "military", "dual-faction choice is permanent")
	assert_true(bool(card.get("face_up", false)))
	assert_eq(int(p1["resources"]["military"]["capacity"]), 1, "military capacity persists")
	assert_eq(int(p1["resources"]["military"]["available"]), 1, "military refreshes at Start")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "industry capacity unchanged")
	assert_false(bool(p1["turn"]["has_processed"]), "processing allowance resets")
	# The processed instance cannot be reprocessed or deployed.
	var reproc = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": dual_id, "resource_faction": "military"},
			}
		)
	)
	assert_false(reproc.get("ok", true), "processed instance must not be reprocessable")
	assert_eq(str(reproc.get("error", "")), "CARD_NOT_IN_HAND")
	var dep = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": dual_id, "payment": {}},
			}
		)
	)
	assert_false(dep.get("ok", true), "processed instance must not be deployable")
	assert_eq(str(dep.get("error", "")), "CARD_NOT_IN_HAND")
