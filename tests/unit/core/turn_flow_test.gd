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
		"match_id": "turn_machine",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func test_phase_order_and_turn_wrap() -> void:
	# Rule 5.1: phases run in order Start, Draw, Development, Combat,
	# Post-Combat Development, End, then the turn passes to the next living
	# player and turn number advances.
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.turn_number), 1)

	var expected_phases := [
		GameStateScript.Phase.DRAW,
		GameStateScript.Phase.DEVELOPMENT,
		GameStateScript.Phase.COMBAT,
		GameStateScript.Phase.POST_COMBAT_DEVELOPMENT,
		GameStateScript.Phase.END,
	]
	for phase in expected_phases:
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
		assert_eq(engine.state.phase, phase)
		assert_eq(int(engine.state.active_seat), 0)

	# END -> next player's START with incremented turn number.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(engine.state.turn_number), 2)

	# Pass the other player's full turn back to the first player.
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
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.turn_number), 3)


func test_start_phase_refreshes_resources_and_readies_units() -> void:
	# Rule 5.1: Start resets once-per-turn flags, refreshes resources, and readies units.
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	assert_true(bool(p1["turn"]["skips_next_draw"]), "first player should skip first draw")
	# Advance to P2 START.
	for _i in range(6):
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
	var p2 = engine.state.get_player(1)
	assert_false(bool(p2["turn"]["has_processed"]), "Start resets has_processed")
	assert_false(bool(p2["turn"]["doctrine_activated"]), "Start resets doctrine_activated")
	assert_eq(int(p2["resources"]["military"]["available"]), int(p2["resources"]["military"]["capacity"]))


func _ffa3_config(first_seat: int) -> Dictionary:
	var factions := ["industry", "military", "commerce"]
	var players: Array = []
	for i in range(3):
		var deck: Array = []
		for j in range(8):
			(
				deck
				. append(
					{
						"card_id": "%s_u%d" % [factions[i], j],
						"name": "U%d" % j,
						"kind": "unit",
						"factions": [factions[i]],
					}
				)
			)
		players.append({"name": "P%d" % (i + 1), "primary_faction": factions[i], "deck_config": deck})
	return {"match_id": "ffa3_first", "seed": 5, "first_player_seat": first_seat, "players": players}


func test_configured_first_player_seat_and_draw_skip_three_player_ffa() -> void:
	# Rule 2.4: configured first player starts; Rule 2.5: only that player skips first draw.
	var engine = GameEngineScript.create_match(_ffa3_config(2))
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 2, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_eq(int(engine.state.first_player_seat), 2)
	assert_eq(int(engine.state.active_seat), 2)
	for seat in range(3):
		var p = engine.state.get_player(seat)
		assert_eq(bool(p["turn"]["skips_next_draw"]), seat == 2, "only configured first player skips draw")
	# Seat 2: START -> DRAW should skip drawing (hand stays 5).
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 2, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.DRAW)
	assert_eq(engine.state.get_player(2)["zones"]["hand"].size(), 5, "first player skips first draw")
	# Finish seat 2's turn: DRAW->DEV->COMBAT->POST-COMBAT DEV->END->seat 0 START.
	for _i in range(5):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 2, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	assert_eq(int(engine.state.active_seat), 0, "turn should wrap to seat 0")
	assert_eq(int(engine.state.turn_number), 2)
	# Seat 0 draws on its first Draw Phase.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.DRAW)
	assert_eq(engine.state.get_player(0)["zones"]["hand"].size(), 6, "non-first player draws normally")


func test_three_player_ffa_player_state_is_independent() -> void:
	# Rule 1.1: each player has independent zones/components; no sharing by default.
	var engine = GameEngineScript.create_match(_ffa3_config(0))
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var leaders := {}
	for seat in range(3):
		var p = engine.state.get_player(seat)
		assert_eq(int(p["life"]), 30)
		assert_eq(p["zones"]["hand"].size(), 5)
		assert_eq(p["zones"]["deck"].size(), 3)
		leaders[str(int(p["leader"]["instance_id"]))] = true
	assert_eq(leaders.size(), 3, "each player has a distinct Leader")
	# P1 advances to DEVELOPMENT and processes one card.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var hand_id = int(engine.state.get_player(0)["zones"]["hand"][0])
	assert_true(
		(
			engine
			. submit_action({"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": hand_id}})
			. get("ok", false)
		)
	)
	var p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2, "P1 capacity increased")
	assert_true(p1["zones"]["processing_zone"].has(hand_id))
	assert_eq(p1["zones"]["hand"].size(), 4)
	# Other players are unaffected and do not share resources/zones.
	var p2 = engine.state.get_player(1)
	var p3 = engine.state.get_player(2)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1, "P2 capacity unaffected")
	assert_eq(int(p2["resources"]["industry"]["capacity"]), 0, "P2 did not gain P1 industry capacity")
	assert_eq(int(p3["resources"]["commerce"]["capacity"]), 1, "P3 capacity unaffected")
	assert_eq(int(p3["resources"]["industry"]["capacity"]), 0)
	assert_eq(p2["zones"]["hand"].size(), 5, "P2 hand unaffected")
	assert_eq(p3["zones"]["hand"].size(), 5, "P3 hand unaffected")
	assert_eq(p2["zones"]["processing_zone"].size(), 0, "P2 processing zone unaffected")
	assert_eq(p3["zones"]["processing_zone"].size(), 0, "P3 processing zone unaffected")
	assert_eq(p2["zones"]["deck"].size(), 3, "P2 deck unaffected")
	assert_eq(p3["zones"]["deck"].size(), 3, "P3 deck unaffected")
	assert_false(p2["zones"]["processing_zone"].has(hand_id))
	assert_false(p3["zones"]["processing_zone"].has(hand_id))


func test_six_player_ffa_turn_rotation_and_draw_counts() -> void:
	# Rule 1.1/2.4/2.5: 6-player FFA runtime; seats rotate in order; first player
	# skips only their own first draw.
	var factions := ["industry", "military", "commerce", "government", "underworld", "industry"]
	var players: Array = []
	for i in range(6):
		var deck: Array = []
		for j in range(8):
			(
				deck
				. append(
					{
						"card_id": "%s_p%d_u%d" % [factions[i], i, j],
						"name": "U%d" % j,
						"kind": "unit",
						"factions": [factions[i]],
					}
				)
			)
		players.append({"name": "P%d" % (i + 1), "primary_faction": factions[i], "deck_config": deck})
	var engine = GameEngineScript.create_match({"match_id": "ffa6", "seed": 9, "players": players})
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_eq(engine.state.players.size(), 6)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.turn_number), 1)
	for seat in range(6):
		assert_eq(int(engine.state.active_seat), seat, "turn should be seat %d" % seat)
		assert_eq(int(engine.state.turn_number), seat + 1)
		# Pass this seat's full turn (6 end_phase actions: START..END -> next START).
		for _i in range(6):
			var r = (
				engine
				. submit_action(
					{
						"action_id": int(engine.state.next_action_id),
						"actor": seat,
						"type": "end_phase",
						"payload": {},
					}
				)
			)
			assert_true(r.get("ok", false), "seat %d end_phase failed: %s" % [seat, str(r)])
	# Back to seat 0 at the start of turn 7.
	assert_eq(int(engine.state.active_seat), 0, "turn order should wrap to seat 0")
	assert_eq(int(engine.state.turn_number), 7)
	assert_eq(int(engine.state.phase), int(GameStateScript.Phase.START))
	# Seat 0 skipped its first draw (still 5); all other seats drew once (6).
	for seat in range(6):
		var expected_hand := 5 if seat == 0 else 6
		assert_eq(engine.state.get_player(seat)["zones"]["hand"].size(), expected_hand, "seat %d hand count" % seat)
