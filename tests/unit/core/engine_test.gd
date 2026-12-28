extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _make_config() -> Dictionary:
	return {
		"match_id": "m2a_test",
		"seed": 12345,
		"players":
		[
			{"name": "P1", "primary_faction": "industry"},
			{"name": "P2", "primary_faction": "military"},
		],
	}


func _start_engine() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_make_config())
	var result = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(result.get("ok", false), "start match should succeed")
	return engine


func test_create_match_initializes_deterministic_state() -> void:
	var a = GameEngineScript.create_match(_make_config())
	var b = GameEngineScript.create_match(_make_config())
	assert_eq(a.state.to_canonical_dict(), b.state.to_canonical_dict(), "same config should produce same state")
	assert_eq(a.state.state_hash(), b.state.state_hash(), "same config should produce same hash")
	assert_eq(a.state.phase, GameStateScript.Phase.SETUP)
	assert_eq(a.state.turn_number, 0)
	assert_eq(a.state.active_seat, 0)
	assert_eq(a.state.players.size(), 2)
	assert_eq(a.state.players[0]["resources"]["industry"]["capacity"], 1)
	assert_eq(a.state.players[0]["resources"]["industry"]["available"], 1)
	assert_eq(a.state.players[0]["resources"]["military"]["capacity"], 0)


func test_state_clone_and_serialization_round_trip() -> void:
	var engine = _start_engine()
	var state = engine.state
	var cloned = state.clone()
	assert_eq(state.to_canonical_dict(), cloned.to_canonical_dict(), "clone should match")
	assert_eq(state.state_hash(), cloned.state_hash(), "clone hash should match")

	var serialized = engine.serialize()
	var restored = GameEngineScript.deserialize(serialized)
	assert_eq(engine.state.to_canonical_dict(), restored.state.to_canonical_dict(), "deserialized state should match")
	assert_eq(engine.state.state_hash(), restored.state.state_hash(), "deserialized hash should match")
	assert_eq(engine.event_log, restored.event_log, "event log should round trip")


func test_canonicalization_sorts_dictionary_keys() -> void:
	var a = {"b": 1, "a": {"d": 2, "c": 3}}
	var b = {"a": {"c": 3, "d": 2}, "b": 1}
	assert_eq(JSON.stringify(GameStateScript.canonicalize(a)), JSON.stringify(GameStateScript.canonicalize(b)))


func test_start_match_is_validated_and_mutates_state() -> void:
	var engine = GameEngineScript.create_match(_make_config())
	var result = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(result.get("ok", false))
	assert_eq(result.get("error", ""), "")
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(engine.state.turn_number, 1)
	assert_eq(engine.state.active_seat, 0)
	assert_eq(engine.event_log[0]["type"], "action_accepted")
	assert_eq(engine.event_log[1]["type"], "match_started")
	assert_eq(engine.event_log[2]["type"], "phase_started")
	assert_eq(engine.event_log[3]["type"], "turn_started")
	assert_eq(engine.event_log[4]["type"], "start_phase_began")


func test_invalid_action_is_rejected_without_mutating_state() -> void:
	var engine = _start_engine()
	var before = engine.state.to_canonical_dict()
	var before_hash = engine.state.state_hash()
	var before_log_size = engine.event_log.size()

	var result = engine.submit_action({"action_id": 2, "actor": 1, "type": "end_phase", "payload": {}})
	assert_false(result.get("ok", true))
	assert_eq(result.get("error", ""), "NOT_ACTIVE_PLAYER")
	assert_true(result.get("events", []).is_empty(), "rejected action should emit no events")
	assert_eq(engine.state.to_canonical_dict(), before, "state should be unchanged")
	assert_eq(engine.state.state_hash(), before_hash, "hash should be unchanged")
	assert_eq(engine.event_log.size(), before_log_size, "event log should be unchanged")


func test_duplicate_action_id_is_rejected() -> void:
	var engine = _start_engine()
	var before = engine.state.to_canonical_dict()
	var result = engine.submit_action({"action_id": 1, "actor": 0, "type": "end_phase", "payload": {}})
	assert_false(result.get("ok", true))
	assert_eq(result.get("error", ""), "DUPLICATE_ACTION_ID")
	assert_eq(engine.state.to_canonical_dict(), before)


func test_end_phase_advances_and_wraps_turn() -> void:
	var engine = _start_engine()
	# START -> DRAW
	var r1 = engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r1.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DRAW)
	# DRAW -> DEVELOPMENT
	var r2 = engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r2.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)
	# DEVELOPMENT -> COMBAT
	var r3 = engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r3.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)
	# COMBAT -> POST_COMBAT_DEVELOPMENT
	var r4 = engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r4.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	# POST_COMBAT_DEVELOPMENT -> END
	var r5 = engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r5.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.END)
	# END -> next player's START
	var r6 = engine.submit_action({"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r6.get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(engine.state.turn_number, 2)
	assert_eq(engine.state.active_seat, 1)


func test_replay_same_actions_produces_identical_hash_and_events() -> void:
	var actions = [
		{"action_id": 1, "actor": 0, "type": "start_match", "payload": {}},
		{"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}},
		{"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}},
		{"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}},
		{"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}},
		{"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}},
		{"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}},
	]

	var engine_a = GameEngineScript.create_match(_make_config())
	var engine_b = GameEngineScript.create_match(_make_config())
	for action in actions:
		var ra = engine_a.submit_action(action)
		var rb = engine_b.submit_action(action)
		assert_true(ra.get("ok", false), "replay action should be ok: %s" % str(action))
		assert_eq(ra, rb, "action result should match for %s" % str(action))

	assert_eq(engine_a.state.state_hash(), engine_b.state.state_hash(), "final hash should match")
	assert_eq(engine_a.event_log, engine_b.event_log, "event logs should match")
	assert_eq(engine_a.state.to_canonical_dict(), engine_b.state.to_canonical_dict(), "final state should match")


func test_player_view_hides_opponent_private_zones() -> void:
	var engine = _start_engine()
	# Manually place a card in opponent hand/deck/operation zone for redaction test.
	engine.state.players[1]["zones"]["hand"] = [101]
	engine.state.players[1]["zones"]["deck"] = [102, 103]
	engine.state.players[1]["zones"]["operation_zone"] = [104]
	engine.state.card_instances["101"] = {
		"instance_id": 101, "card_id": "secret_hand", "owner_seat": 1, "controller_seat": 1, "zone": "hand"
	}
	engine.state.card_instances["102"] = {
		"instance_id": 102, "card_id": "secret_deck", "owner_seat": 1, "controller_seat": 1, "zone": "deck"
	}
	engine.state.card_instances["103"] = {
		"instance_id": 103, "card_id": "secret_deck_2", "owner_seat": 1, "controller_seat": 1, "zone": "deck"
	}
	engine.state.card_instances["104"] = {
		"instance_id": 104,
		"card_id": "secret_operation",
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "operation_zone"
	}

	var view = engine.get_player_view(0)
	var opponent = view["players"][1]
	assert_eq(int(opponent["zone_counts"]["hand"]), 1)
	assert_eq(int(opponent["zone_counts"]["deck"]), 2)
	assert_eq(int(opponent["zone_counts"]["operation_zone"]), 1)
	# Hidden zones must not expose identities or ids.
	assert_false(opponent["zones"]["hand"].has("cards"), "opponent hand cards should not be visible")
	assert_false(opponent["zones"]["deck"].has("cards"), "opponent deck cards should not be visible")
	var op_cards = opponent["zones"]["operation_zone"]["cards"]
	assert_eq(op_cards.size(), 1)
	assert_true(bool(op_cards[0].get("face_down", false)), "opponent operation should be face down")
	assert_false(op_cards[0].has("card_id"), "opponent operation identity must be hidden")
	assert_false(op_cards[0].has("instance_id"), "opponent operation instance id must be hidden")

	# Owner view should see own hand ids.
	var own_view = engine.get_player_view(1)
	var own = own_view["players"][1]
	assert_true(own["zones"]["hand"].has("cards"))
	assert_eq(int(own["zones"]["hand"]["cards"][0]["instance_id"]), 101)
	assert_eq(str(own["zones"]["hand"]["cards"][0]["card_id"]), "secret_hand")


func test_concede_ends_two_player_game() -> void:
	var engine = _start_engine()
	var result = engine.submit_action({"action_id": 2, "actor": 1, "type": "concede", "payload": {}})
	assert_true(result.get("ok", false))
	assert_true(engine.state.game_over)
	assert_eq(engine.state.winner_seat, 0)
	assert_false(engine.state.is_draw)
	var last = engine.event_log[engine.event_log.size() - 1]
	assert_eq(last["type"], "game_ended")
	var won = engine.event_log[engine.event_log.size() - 2]
	assert_eq(won["type"], "game_won")


func test_zone_uniqueness_invariant_holds_after_basic_actions() -> void:
	var config := _make_config()
	for i in range(config["players"].size()):
		var faction := str(config["players"][i]["primary_faction"])
		config["players"][i]["deck_config"] = []
		for n in range(6):
			config["players"][i]["deck_config"].append(
				{"card_id": "%s_%d" % [faction, n], "name": "C%d" % n, "kind": "unit", "factions": [faction]}
			)
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# Advance to development and process one card.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	var hand_id := int(p1["zones"]["hand"][0])
	assert_true(
		(
			engine
			. submit_action({"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": hand_id}})
			. get("ok", false)
		)
	)

	for p in engine.state.players:
		var seen := {}
		var zones: Dictionary = p.get("zones", {})
		for zone_name in zones.keys():
			for raw_id in zones.get(zone_name, []):
				var key := str(int(raw_id))
				assert_false(seen.has(key), "instance %s duplicated across zones" % key)
				seen[key] = str(zone_name)
	for key in engine.state.card_instances.keys():
		var card: Dictionary = engine.state.card_instances[key]
		var zone := str(card.get("zone", ""))
		assert_true(zone != "", "card must have a zone")


func test_out_of_turn_actions_are_rejected_outside_declared_windows() -> void:
	var config := _make_config()
	for i in range(config["players"].size()):
		var faction := str(config["players"][i]["primary_faction"])
		config["players"][i]["deck_config"] = []
		for n in range(6):
			config["players"][i]["deck_config"].append(
				{"card_id": "%s_%d" % [faction, n], "name": "C%d" % n, "kind": "unit", "factions": [faction]}
			)
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# Advance to P1 DEVELOPMENT.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.DEVELOPMENT)

	# Non-active player cannot take a development action.
	var p2 = engine.state.get_player(1)
	var hand_id := int(p2["zones"]["hand"][0])
	var res = engine.submit_action(
		{"action_id": 4, "actor": 1, "type": "process_card", "payload": {"instance_id": hand_id}}
	)
	assert_false(res.get("ok", true), "out-of-turn player must not process")
	assert_eq(str(res.get("error", "")), "NOT_ACTIVE_PLAYER")

	# Non-active player cannot end the active player's phase.
	var res2 = engine.submit_action({"action_id": 4, "actor": 1, "type": "end_phase", "payload": {}})
	assert_false(res2.get("ok", true), "out-of-turn player must not end phase")
	assert_eq(str(res2.get("error", "")), "NOT_ACTIVE_PLAYER")
