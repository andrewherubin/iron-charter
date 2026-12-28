extends "res://tests/framework/test_case.gd"
## Own-deck look/search/mill primitives (designer-approved 2026-12-28).
## Covers hidden information, deterministic ordering/shuffles, auto-resolution,
## decision validation/rejection, clone/serialize/replay, events, and runtime
## schema-v2 selector conversion.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const DeterministicRngScript = preload("res://src/core/rng.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const DecisionManagerScript = preload("res://src/core/decision_manager.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const LaunchDecisionsScript = preload("res://src/ai/launch_decisions.gd")


func _card_spec(card_id: String, kind: String = "unit") -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id.to_upper(),
		"kind": kind,
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
	}


func _directive_spec(card_id: String, effects: Array) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id.to_upper(),
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": effects.duplicate(true),
	}


func _submit(engine, action: Dictionary) -> Dictionary:
	var to_submit: Dictionary = action.duplicate(true)
	to_submit["action_id"] = int(engine.state.next_action_id)
	return engine.submit_action(to_submit)


func _engine_at_development(seed_value: int = 37):
	var p1_deck: Array = []
	var p2_deck: Array = []
	for i in range(8):
		p1_deck.append(_card_spec("setup_ind_%d" % i))
		p2_deck.append(_card_spec("setup_mil_%d" % i))
	var config := {
		"match_id": "deck_selection_test",
		"seed": seed_value,
		"first_player_seat": 0,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(_submit(engine, {"actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	assert_true(_submit(engine, {"actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(_submit(engine, {"actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	return engine


func _set_deck(engine, specs: Array) -> Array:
	var player: Dictionary = engine.state.get_player(0)
	for raw_id in player["zones"]["deck"]:
		engine.state.card_instances.erase(str(int(raw_id)))
	player["zones"]["deck"] = []
	var ids: Array = []
	for raw_spec in specs:
		var spec: Dictionary = raw_spec
		var runtime: Dictionary = spec.duplicate(true)
		if not runtime.has("effects"):
			runtime["effects"] = []
		if not runtime.has("abilities"):
			runtime["abilities"] = []
		var iid: int = engine._create_card_instance(0, runtime, "deck")
		var card: Dictionary = engine.state.card_instances[str(iid)]
		card["zone"] = "deck"
		card["face_up"] = false
		player["zones"]["deck"].append(iid)
		ids.append(iid)
	return ids


func _add_hand_directive(engine, effects: Array, card_id: String = "test_deck_directive") -> int:
	var player: Dictionary = engine.state.get_player(0)
	var iid: int = engine._create_card_instance(0, _directive_spec(card_id, effects), "hand")
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "hand"
	card["face_up"] = false
	player["zones"]["hand"].append(iid)
	return iid


func _play_directive(engine, directive_id: int) -> Dictionary:
	return _submit(
		engine,
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": directive_id, "payment": {}},
		}
	)


func _answer(engine, decision_id: int, response: Dictionary, actor: int = 0) -> Dictionary:
	return _submit(
		engine,
		{
			"actor": actor,
			"type": "answer_decision",
			"payload": {"decision_id": decision_id, "response": response},
		}
	)


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _hand_ids(engine, seat: int = 0) -> Array:
	var out: Array = []
	for raw in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		out.append(int(raw))
	return out


func _deck_ids(engine, seat: int = 0) -> Array:
	var out: Array = []
	for raw in engine.state.get_player(seat).get("zones", {}).get("deck", []):
		out.append(int(raw))
	return out


func _pending(engine) -> Dictionary:
	return DecisionManagerScript.active(engine)


func _view_json(view: Dictionary) -> String:
	return JSON.stringify(GameStateScript.canonicalize(view))


func test_look_top_select_private_choice_opponent_cannot_see_looked_cards() -> void:
	var engine = _engine_at_development()
	var ids := _set_deck(
		engine,
		[
			_card_spec("look_unit_a"),
			_card_spec("look_infra_b", "infrastructure"),
			_card_spec("look_unit_c"),
			_card_spec("look_unit_d"),
			_card_spec("look_unit_e"),
			_card_spec("look_unit_f"),
		]
	)
	var unit_a := int(ids[0])
	var unit_c := int(ids[2])
	var hand_before := _hand_ids(engine)
	var directive_id := _add_hand_directive(
		engine,
		[
			{
				"op": "look_top_select",
				"selector": {"controller": "self", "zone": "deck", "kinds": ["unit"]},
				"count": 3,
				"take": 1,
			}
		]
	)
	var play := _play_directive(engine, directive_id)
	assert_true(play.get("ok", false), "look directive should play: %s" % str(play))
	var decision := _pending(engine)
	assert_eq(str(decision.get("kind", "")), "hidden_zone_search")
	assert_eq(int(decision.get("seat", -1)), 0)
	assert_eq(decision.get("options", []).size(), 2, "only matching top-N units are options")
	var options: Array = decision.get("options", [])
	assert_eq(int((options[0] as Dictionary).get("instance_id", -1)), unit_a, "options preserve top-to-bottom order")
	assert_eq(int((options[1] as Dictionary).get("instance_id", -1)), unit_c)
	var owner_view: Dictionary = engine.get_player_view(0)
	var owner_projected: Dictionary = (owner_view["pending_decisions"] as Array)[0]
	assert_eq(owner_projected.get("options", []).size(), 2)
	assert_eq((owner_projected.get("legal_responses", []) as Array).size(), 3, "decline plus two single picks")
	var owner_json := _view_json(owner_view)
	assert_true(owner_json.contains("look_unit_a"), "owner sees private looked card identity")
	assert_true(owner_json.contains("look_unit_c"), "owner sees private looked card identity")
	var opponent_view: Dictionary = engine.get_player_view(1)
	var opponent_marker: Dictionary = (opponent_view["pending_decisions"] as Array)[0]
	assert_eq(opponent_marker.keys().size(), 3, "opponent sees only decision id/kind/seat marker")
	assert_eq(str(opponent_marker.get("kind", "")), "hidden_zone_search")
	var opponent_json := _view_json(opponent_view)
	for secret in ["look_unit_a", "look_unit_c", "look_infra_b", "LOOK_UNIT_A", "LOOK_UNIT_C"]:
		assert_false(opponent_json.contains(secret), "opponent view must not leak looked card %s" % secret)
	assert_false(opponent_json.contains("legal_responses"))
	assert_false(opponent_json.contains("resolution_frames"))
	assert_eq(_hand_ids(engine), hand_before, "no cards drawn before resolving the choice")
	var answer := _answer(engine, int(decision.get("decision_id", 0)), {"instance_ids": [unit_c]})
	assert_true(answer.get("ok", false), "owner answer should resolve: %s" % str(answer))
	assert_true(_pending(engine).is_empty())
	var hand_after := _hand_ids(engine)
	assert_eq(hand_after.size(), hand_before.size() + 1)
	assert_true(hand_after.has(unit_c), "selected card entered hand")
	var deck_after := _deck_ids(engine)
	assert_eq(
		deck_after, [int(ids[3]), int(ids[4]), int(ids[5]), unit_a, int(ids[1])], "rest of looked cards bottom in order"
	)
	assert_false(engine.state.card_instances[str(unit_c)].get("face_up", true))
	# Selected cards stay hidden in hand; opponent sees only a card count.
	var post_opponent_json := _view_json(engine.get_player_view(1))
	assert_false(post_opponent_json.contains("look_unit_c"), "hand card identity stays hidden after look")
	for raw_id in [int(ids[3]), int(ids[4]), int(ids[5]), unit_a, int(ids[1])]:
		var card_id := str(engine.state.card_instances[str(raw_id)].get("card_id", ""))
		assert_false(post_opponent_json.contains(card_id), "remaining deck identity stays hidden: %s" % card_id)


func test_look_top_select_auto_resolution_cases_and_bottom_order() -> void:
	# take covers all legal matches -> no prompt
	var engine = _engine_at_development()
	var ids := _set_deck(
		engine, [_card_spec("auto_a"), _card_spec("auto_b"), _card_spec("auto_c"), _card_spec("auto_d")]
	)
	var hand_before := _hand_ids(engine)
	var directive_id := _add_hand_directive(engine, [{"op": "look_top_select", "count": 2, "take": 2}])
	var play := _play_directive(engine, directive_id)
	assert_true(play.get("ok", false))
	assert_true(_pending(engine).is_empty(), "take covers all matches auto-resolves")
	assert_true(_events_of_type(play.get("events", []), "decision_requested").is_empty(), "no prompt event")
	var hand_after := _hand_ids(engine)
	assert_eq(hand_after.size(), hand_before.size() + 2)
	assert_true(hand_after.has(int(ids[0])) and hand_after.has(int(ids[1])))
	assert_eq(_deck_ids(engine), [int(ids[2]), int(ids[3])])
	# no matching cards -> auto, all looked cards to bottom preserving order
	var engine2 = _engine_at_development()
	var ids2 := _set_deck(
		engine2, [_card_spec("nomatch_a"), _card_spec("nomatch_b"), _card_spec("nomatch_c", "infrastructure")]
	)
	var hand_before2 := _hand_ids(engine2)
	var directive2 := _add_hand_directive(
		engine2,
		[
			{
				"op": "look_top_select",
				"selector": {"controller": "self", "zone": "deck", "kinds": ["infrastructure"]},
				"count": 2,
				"take": 1,
			}
		]
	)
	var play2 := _play_directive(engine2, directive2)
	assert_true(play2.get("ok", false))
	assert_true(_pending(engine2).is_empty(), "no matching filter result auto-resolves")
	assert_eq(_hand_ids(engine2), hand_before2)
	assert_eq(_deck_ids(engine2), [int(ids2[2]), int(ids2[0]), int(ids2[1])])
	assert_true(_events_of_type(play2.get("events", []), "decision_requested").is_empty())
	# take=0 -> auto bottom all with no hand change
	var engine3 = _engine_at_development()
	var ids3 := _set_deck(engine3, [_card_spec("zero_a"), _card_spec("zero_b"), _card_spec("zero_c")])
	var hand_before3 := _hand_ids(engine3)
	assert_true(
		_play_directive(engine3, _add_hand_directive(engine3, [{"op": "look_top_select", "count": 2, "take": 0}])).get(
			"ok", false
		)
	)
	assert_true(_pending(engine3).is_empty())
	assert_eq(_hand_ids(engine3), hand_before3)
	assert_eq(_deck_ids(engine3), [int(ids3[2]), int(ids3[0]), int(ids3[1])])
	# count<=0 -> no-op
	var engine4 = _engine_at_development()
	var ids4 := _set_deck(engine4, [_card_spec("count0_a"), _card_spec("count0_b")])
	assert_true(
		_play_directive(engine4, _add_hand_directive(engine4, [{"op": "look_top_select", "count": 0, "take": 1}])).get(
			"ok", false
		)
	)
	assert_true(_pending(engine4).is_empty())
	assert_eq(_deck_ids(engine4), [int(ids4[0]), int(ids4[1])])
	# short deck: count exceeds deck size, take covers all cards
	var engine5 = _engine_at_development()
	var ids5 := _set_deck(engine5, [_card_spec("short_a"), _card_spec("short_b")])
	var hand_before5 := _hand_ids(engine5)
	assert_true(
		_play_directive(engine5, _add_hand_directive(engine5, [{"op": "look_top_select", "count": 5, "take": 5}])).get(
			"ok", false
		)
	)
	assert_true(_pending(engine5).is_empty())
	assert_eq(_hand_ids(engine5).size(), hand_before5.size() + 2)
	assert_eq(_deck_ids(engine5), [])
	assert_true(_hand_ids(engine5).has(int(ids5[0])) and _hand_ids(engine5).has(int(ids5[1])))


func _run_search_choice_scenario(seed_value: int) -> Dictionary:
	var engine = _engine_at_development(seed_value)
	var ids := _set_deck(
		engine,
		[
			_card_spec("sdeck_a"),
			_card_spec("sdeck_b"),
			_card_spec("sdeck_c"),
			_card_spec("sdeck_d"),
			_card_spec("sdeck_e"),
		]
	)
	var directive_id := _add_hand_directive(
		engine,
		[
			{
				"op": "search_deck",
				"selector": {"controller": "self", "zone": "deck", "kinds": ["unit"]},
				"take": 1,
			}
		]
	)
	var play := _play_directive(engine, directive_id)
	return {"engine": engine, "ids": ids, "play": play}


func test_search_deck_reveal_shuffle_determinism_and_replay() -> void:
	var first := _run_search_choice_scenario(73)
	var engine = first["engine"]
	var ids: Array = first["ids"]
	var delivered: Dictionary = first["play"]
	assert_true(delivered.get("ok", false))
	var decision := _pending(engine)
	assert_eq(str(decision.get("kind", "")), "hidden_zone_search")
	var options: Array = decision.get("options", [])
	assert_eq(options.size(), 5)
	var option_ids: Array = []
	for raw_option in options:
		option_ids.append(int((raw_option as Dictionary).get("instance_id", -1)))
	var sorted_ids: Array = ids.duplicate()
	sorted_ids.sort()
	assert_eq(option_ids, sorted_ids, "search options are sorted deterministically by instance id")
	var hand_before := _hand_ids(engine)
	var rng_before: Array = engine.state.rng_state.duplicate()
	var expected_rng: Array = engine.state.rng_state.duplicate()
	var expected_deck: Array = ids.duplicate()
	expected_deck.erase(int(ids[2]))
	var rng = DeterministicRngScript.new(0)
	assert_true(rng.set_state(expected_rng))
	rng.shuffle(expected_deck)
	expected_rng = rng.get_state()
	var answer := _answer(engine, int(decision.get("decision_id", 0)), {"instance_ids": [int(ids[2])]})
	assert_true(answer.get("ok", false), "search answer should resolve: %s" % str(answer))
	assert_eq(_deck_ids(engine), expected_deck, "search shuffle matches DeterministicRng state sequence")
	assert_eq(engine.state.rng_state, expected_rng, "engine RNG state advances identically after shuffle")
	assert_true(_hand_ids(engine).has(int(ids[2])), "searched card enters hand")
	assert_eq(_hand_ids(engine).size(), hand_before.size() + 1)
	var revealed := _events_of_type(answer.get("events", []), "card_revealed")
	assert_eq(revealed.size(), 1, "selected search card is publicly revealed")
	var reveal_payload: Dictionary = (revealed[0] as Dictionary).get("payload", {})
	assert_eq(int(reveal_payload.get("amount", 0)), 1)
	var reveal_context: Dictionary = reveal_payload.get("context", {})
	assert_eq(reveal_context.get("card_ids", []), ["sdeck_c"])
	var shuffled := _events_of_type(answer.get("events", []), "deck_shuffled")
	assert_eq(shuffled.size(), 1, "successful search emits deck_shuffled")
	var shuffle_payload: Dictionary = (shuffled[0] as Dictionary).get("payload", {})
	assert_eq(int(shuffle_payload.get("subject", -1)), 0)
	assert_eq(str(shuffle_payload.get("context", {}).get("owner_seat", -1)), "0")
	# Hidden info after search: opponent never sees unselected/remaining deck identities.
	var opponent_json := _view_json(engine.get_player_view(1))
	for raw_id in expected_deck:
		var card_id := str(engine.state.card_instances[str(int(raw_id))].get("card_id", ""))
		assert_false(opponent_json.contains(card_id), "opponent view must not leak post-shuffle deck card %s" % card_id)
	assert_false(opponent_json.contains("sdeck_c"), "searched card identity stays hidden after entering hand")
	# Same seed + setup + actions produce identical final state/deck/events.
	var second := _run_search_choice_scenario(73)
	var engine2 = second["engine"]
	var decision2 := _pending(engine2)
	assert_true(
		(
			_answer(engine2, int(decision2.get("decision_id", 0)), {"instance_ids": [int((second["ids"] as Array)[2])]})
			. get("ok", false)
		)
	)
	assert_eq(engine.state.state_hash(), engine2.state.state_hash(), "search replay hash matches")
	assert_eq(_deck_ids(engine), _deck_ids(engine2), "search replay deck order matches")
	assert_ne(engine.state.rng_state, rng_before, "successful search consumes RNG deterministically")


func test_search_deck_auto_unique_match_and_failed_search_no_shuffle() -> void:
	# Unique infrastructure match auto-resolves and still reveals/shuffles.
	var engine = _engine_at_development()
	var ids := _set_deck(
		engine,
		[
			_card_spec("auto_unit_a"),
			_card_spec("auto_infra_b", "infrastructure"),
			_card_spec("auto_unit_c"),
			_card_spec("auto_unit_d"),
		]
	)
	var hand_before := _hand_ids(engine)
	var directive_id := _add_hand_directive(
		engine,
		[
			{
				"op": "search_deck",
				"selector": {"controller": "self", "zone": "deck", "kinds": ["infrastructure"]},
				"take": 1,
			}
		]
	)
	var expected_deck: Array = [int(ids[0]), int(ids[2]), int(ids[3])]
	var rng = DeterministicRngScript.new(0)
	assert_true(rng.set_state(engine.state.rng_state.duplicate()))
	rng.shuffle(expected_deck)
	var play := _play_directive(engine, directive_id)
	assert_true(play.get("ok", false), "unique search auto-play succeeds: %s" % str(play))
	assert_true(_pending(engine).is_empty(), "unique search auto-resolves without prompt")
	assert_true(_events_of_type(play.get("events", []), "decision_requested").is_empty())
	assert_true(_hand_ids(engine).has(int(ids[1])))
	assert_eq(_hand_ids(engine).size(), hand_before.size() + 1)
	assert_eq(_deck_ids(engine), expected_deck)
	assert_eq(_events_of_type(play.get("events", []), "card_revealed").size(), 1)
	assert_eq(_events_of_type(play.get("events", []), "deck_shuffled").size(), 1)
	assert_eq(rng.get_state(), engine.state.rng_state)
	# Failed search (no match) changes nothing and does NOT shuffle.
	var engine2 = _engine_at_development()
	var ids2 := _set_deck(engine2, [_card_spec("fail_a"), _card_spec("fail_b"), _card_spec("fail_c")])
	var hand_before2 := _hand_ids(engine2)
	var directive2 := _add_hand_directive(
		engine2,
		[
			{
				"op": "search_deck",
				"selector": {"controller": "self", "zone": "deck", "kinds": ["infrastructure"]},
				"take": 1,
			}
		]
	)
	var rng_before2: Array = engine2.state.rng_state.duplicate()
	var play2 := _play_directive(engine2, directive2)
	assert_true(play2.get("ok", false))
	assert_true(_pending(engine2).is_empty())
	assert_true(_events_of_type(play2.get("events", []), "decision_requested").is_empty())
	assert_eq(_hand_ids(engine2), hand_before2)
	assert_eq(
		_deck_ids(engine2), [int(ids2[0]), int(ids2[1]), int(ids2[2])], "failed search leaves deck order unchanged"
	)
	assert_eq(engine2.state.rng_state, rng_before2, "failed search does not consume RNG")
	assert_true(_events_of_type(play2.get("events", []), "card_revealed").is_empty())
	assert_true(_events_of_type(play2.get("events", []), "deck_shuffled").is_empty())
	for raw_id2 in ids2:
		assert_eq(str(engine2.state.card_instances[str(int(raw_id2))].get("zone", "")), "deck")
	# take=0 is also a failed/no-op search (no shuffle).
	var engine3 = _engine_at_development()
	var ids3 := _set_deck(engine3, [_card_spec("take0_a"), _card_spec("take0_b")])
	var rng_before3: Array = engine3.state.rng_state.duplicate()
	assert_true(
		_play_directive(engine3, _add_hand_directive(engine3, [{"op": "search_deck", "take": 0}])).get("ok", false)
	)
	assert_eq(_deck_ids(engine3), [int(ids3[0]), int(ids3[1])])
	assert_eq(engine3.state.rng_state, rng_before3)
	assert_true(_pending(engine3).is_empty())


func test_search_deck_decision_rejections_clone_serialize_json_roundtrip() -> void:
	var first := _run_search_choice_scenario(91)
	var engine = first["engine"]
	var ids: Array = first["ids"]
	var decision := _pending(engine)
	var decision_id := int(decision.get("decision_id", 0))
	var hash_before: String = engine.state.state_hash()
	# Wrong seat
	var wrong := _answer(engine, decision_id, {"instance_ids": [int(ids[0])]}, 1)
	assert_false(wrong.get("ok", true))
	assert_eq(str(wrong.get("error", "")), "NOT_DECISION_CONTROLLER")
	assert_eq(engine.state.state_hash(), hash_before)
	# Stale decision id
	var stale := _answer(engine, decision_id + 50, {"instance_ids": [int(ids[0])]})
	assert_false(stale.get("ok", true))
	assert_eq(str(stale.get("error", "")), "DECISION_STALE")
	assert_eq(engine.state.state_hash(), hash_before)
	# Invalid option id / duplicate option id / wrong shape
	for response in [
		{"instance_ids": [999999]},
		{"instance_ids": [int(ids[0]), int(ids[0])]},
		{"instance_ids": "nope"},
		{"wrong": [int(ids[0])]},
	]:
		var rejected := _answer(engine, decision_id, response)
		assert_false(rejected.get("ok", true))
		assert_eq(str(rejected.get("error", "")), "INVALID_DECISION_RESPONSE")
		assert_eq(engine.state.state_hash(), hash_before)
	# Handle other actions blocked while decision pending.
	var blocked := _submit(engine, {"actor": 0, "type": "end_phase", "payload": {}})
	assert_false(blocked.get("ok", true))
	assert_eq(str(blocked.get("error", "")), "PENDING_DECISION")
	assert_eq(engine.state.state_hash(), hash_before)
	# Clone / serialize / JSON round-trip mid-decision.
	var cloned_state = engine.state.clone()
	assert_eq(cloned_state.state_hash(), hash_before)
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), hash_before)
	var parsed = JSON.parse_string(JSON.stringify(engine.serialize()))
	assert_true(parsed is Dictionary)
	var restored_json = GameEngineScript.deserialize(parsed)
	assert_eq(restored_json.state.state_hash(), hash_before)
	for candidate in [engine, restored, restored_json]:
		var answer := _answer(candidate, decision_id, {"instance_ids": [int(ids[1])]})
		assert_true(answer.get("ok", false), "mid-decision answer resumes after round-trip: %s" % str(answer))
	assert_eq(engine.state.state_hash(), restored.state.state_hash())
	assert_eq(engine.state.state_hash(), restored_json.state.state_hash())
	assert_true(_pending(engine).is_empty())
	# Duplicate answer rejected without mutation.
	var hash_after: String = engine.state.state_hash()
	var duplicate := _answer(engine, decision_id, {"instance_ids": [int(ids[0])]})
	assert_false(duplicate.get("ok", true))
	assert_eq(str(duplicate.get("error", "")), "DECISION_ALREADY_ANSWERED")
	assert_eq(engine.state.state_hash(), hash_after)


func test_mill_cards_public_graveyard_events_and_short_deck() -> void:
	var engine = _engine_at_development()
	var ids := _set_deck(
		engine, [_card_spec("mill_a"), _card_spec("mill_b"), _card_spec("mill_c"), _card_spec("mill_d")]
	)
	var hand_before := _hand_ids(engine)
	var directive_id := _add_hand_directive(engine, [{"op": "mill_cards", "count": 3}])
	var play := _play_directive(engine, directive_id)
	assert_true(play.get("ok", false), "mill directive should play: %s" % str(play))
	assert_true(_pending(engine).is_empty(), "mill never prompts")
	assert_true(_events_of_type(play.get("events", []), "decision_requested").is_empty())
	assert_eq(_hand_ids(engine), hand_before, "mill does not change hand")
	assert_eq(_deck_ids(engine), [int(ids[3])])
	var grave_ids: Array = []
	for raw_id in engine.state.get_player(0).get("zones", {}).get("graveyard", []):
		grave_ids.append(int(raw_id))
	assert_eq(grave_ids.slice(0, 3), [int(ids[0]), int(ids[1]), int(ids[2])], "top cards milled in top-to-bottom order")
	var mill_events: Array = []
	for raw_event in _events_of_type(play.get("events", []), "card_entered_graveyard"):
		var payload: Dictionary = (raw_event as Dictionary).get("payload", {})
		if str(payload.get("from_zone", "")) == "deck":
			mill_events.append(raw_event)
	assert_eq(mill_events.size(), 3, "each milled card emits card_entered_graveyard")
	for i in range(mill_events.size()):
		var mill_payload: Dictionary = (mill_events[i] as Dictionary).get("payload", {})
		assert_eq(int(mill_payload.get("instance_id", -1)), int(ids[i]))
		assert_eq(str(mill_payload.get("from_zone", "")), "deck")
		assert_eq(str(mill_payload.get("to_zone", "")), "graveyard")
		assert_eq(int(mill_payload.get("graveyard_seat", -1)), 0)
	# Public graveyard: opponent sees all milled card identities.
	var opponent_view: Dictionary = engine.get_player_view(1)
	var opponent_grave: Array = (
		((opponent_view["players"] as Array)[0] as Dictionary).get("zones", {}).get("graveyard", {}).get("cards", [])
	)
	assert_true(opponent_grave.size() >= 3)
	var grave_card_ids: Array = []
	for raw_card in opponent_grave:
		grave_card_ids.append(str((raw_card as Dictionary).get("card_id", "")))
	assert_eq(grave_card_ids.slice(0, 3), ["mill_a", "mill_b", "mill_c"], "milled cards are public in graveyard")
	# Short deck: count larger than remaining deck mills as many as available.
	var engine2 = _engine_at_development()
	var ids2 := _set_deck(engine2, [_card_spec("short_mill_a"), _card_spec("short_mill_b")])
	var play2 := _play_directive(engine2, _add_hand_directive(engine2, [{"op": "mill_cards", "count": 5}]))
	assert_true(play2.get("ok", false))
	assert_eq(_deck_ids(engine2), [])
	var mill_events2: Array = []
	for raw_event2 in _events_of_type(play2.get("events", []), "card_entered_graveyard"):
		var payload2: Dictionary = (raw_event2 as Dictionary).get("payload", {})
		if str(payload2.get("from_zone", "")) == "deck":
			mill_events2.append(raw_event2)
	assert_eq(mill_events2.size(), 2)
	assert_true(engine2.state.card_instances[str(int(ids2[0]))].get("zone", "") == "graveyard")
	assert_true(engine2.state.card_instances[str(int(ids2[1]))].get("zone", "") == "graveyard")
	# Empty deck mill is a no-op with no error and no milled-card events.
	var engine3 = _engine_at_development()
	_set_deck(engine3, [])
	var play3 := _play_directive(engine3, _add_hand_directive(engine3, [{"op": "mill_cards", "count": 3}]))
	assert_true(play3.get("ok", false))
	var mill_events3: Array = []
	for raw_event3 in _events_of_type(play3.get("events", []), "card_entered_graveyard"):
		var payload3: Dictionary = (raw_event3 as Dictionary).get("payload", {})
		if str(payload3.get("from_zone", "")) == "deck":
			mill_events3.append(raw_event3)
	assert_true(mill_events3.is_empty())


func test_bounds_and_selector_validation_errors_are_stable() -> void:
	var engine = _engine_at_development()
	var ids := _set_deck(engine, [_card_spec("err_a"), _card_spec("err_b")])
	var hash_before: String = engine.state.state_hash()
	var bad_effects: Array = [
		{"op": "look_top_select", "count": 11, "take": 1},
		{"op": "look_top_select", "count": 1, "take": 7},
		{
			"op": "look_top_select",
			"count": 1,
			"take": 1,
			"selector": {"controller": "opposing", "zone": "deck", "kinds": ["unit"]}
		},
		{
			"op": "look_top_select",
			"count": 1,
			"take": 1,
			"selector": {"controller": "self", "zone": "hand", "kinds": ["unit"]}
		},
		{
			"op": "look_top_select",
			"count": 1,
			"take": 1,
			"selector": {"controller": "self", "zone": "deck", "kinds": ["player"]}
		},
		{"op": "search_deck", "take": 7},
		{"op": "search_deck", "take": 1, "selector": {"controller": "any", "zone": "deck", "kinds": ["unit"]}},
		{
			"op": "search_deck",
			"take": 1,
			"selector": {"controller": "self", "zone": "deck", "filters": [{"id": "not_a_filter"}]}
		},
		{"op": "search_deck", "count": 1, "take": 1},
		{"op": "mill_cards", "count": 11},
		{"op": "mill_cards", "count": 1, "take": 1},
		{"op": "mill_cards", "count": -1},
	]
	for raw_effect in bad_effects:
		var events: Array = []
		var result: Dictionary = EffectExecutor.apply_effect(engine, 0, raw_effect, {}, events)
		assert_false(result.get("ok", true), "invalid deck op must fail: %s" % str(raw_effect))
		assert_eq(str(result.get("error", "")), "INVALID_EFFECT", "stable error for %s" % str(raw_effect))
		assert_eq(engine.state.state_hash(), hash_before, "invalid deck op must not mutate state")
	# A named selector resolves only from the ability selector map at runtime.
	var context_events: Array = []
	var missing_named: Dictionary = EffectExecutor.apply_effect(
		engine, 0, {"op": "search_deck", "selector": "missing_slot", "take": 1}, {}, context_events
	)
	assert_false(missing_named.get("ok", true))
	assert_eq(str(missing_named.get("error", "")), "INVALID_EFFECT")
	assert_eq(_deck_ids(engine), [int(ids[0]), int(ids[1])])


func test_schema_v2_named_and_inline_selector_runtime_conversion() -> void:
	var definition := {
		"schema_version": 2,
		"id": "v2_deck_directive",
		"name": "V2 Deck Directive",
		"type": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Look",
				"timing": "development",
				"selectors":
				{
					"unit_filter":
					{
						"controller": "self",
						"zone": "deck",
						"kinds": ["unit"],
						"filters": [{"id": "power_gte", "params": {"n": 2}}],
					}
				},
				"effects":
				[
					{"op": "look_top_select", "selector": "unit_filter", "count": 3, "take": 1},
					{"op": "search_deck", "selector": "unit_filter", "take": 1},
					{"op": "mill_cards", "count": 1},
				],
			}
		],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(definition)
	var effects: Array = runtime.get("effects", [])
	assert_eq(effects.size(), 3)
	var look_effect: Dictionary = effects[0]
	assert_false(look_effect.has("target"), "deck filter selector is never converted into a target")
	assert_true(look_effect.get("selector", null) is Dictionary, "named selector is resolved inline for runtime")
	assert_eq(str((look_effect["selector"] as Dictionary).get("zone", "")), "deck")
	assert_eq(int(look_effect.get("count", 0)), 3)
	assert_eq(int(look_effect.get("take", 0)), 1)
	assert_eq(str((effects[1] as Dictionary)["selector"].get("controller", "")), "self")
	# Legacy-runtime inline selectors are also accepted directly.
	var inline_runtime := _directive_spec(
		"inline_deck_directive",
		[
			{
				"op": "look_top_select",
				"selector": {"controller": "owner", "zone": "deck", "kinds": ["unit"]},
				"count": 1,
				"take": 1,
			}
		]
	)
	var engine = _engine_at_development()
	var ids := _set_deck(engine, [_card_spec("inline_unit"), _card_spec("inline_other")])
	var inherited: Dictionary = JSON.parse_string(JSON.stringify(inline_runtime))
	var directive_id := _add_hand_directive(engine, inherited.get("effects", []), "inline_deck_directive")
	assert_true(_play_directive(engine, directive_id).get("ok", false))
	assert_true(_pending(engine).is_empty())
	assert_true(_hand_ids(engine).has(int(ids[0])))


func test_decisions_and_ai_handle_hidden_zone_search_owner_only() -> void:
	assert_true(DecisionManagerScript.is_known_kind("hidden_zone_search"))
	var engine = _run_search_choice_scenario(123)["engine"]
	var decision := _pending(engine)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var answer_actions: Array = []
	for raw_action in legal:
		if str((raw_action as Dictionary).get("type", "")) == "answer_decision":
			answer_actions.append(raw_action)
	assert_true(not answer_actions.is_empty(), "legal answer actions exist for owner")
	for raw_action in answer_actions:
		assert_eq(int((raw_action as Dictionary).get("actor", -1)), 0)
	var view: Dictionary = engine.get_player_view(0)
	var bot_pick: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(bot_pick.get("type", "")), "answer_decision")
	var payload: Dictionary = bot_pick.get("payload", {})
	var response: Dictionary = payload.get("response", {})
	var picked_ids: Array = response.get("instance_ids", [])
	assert_eq(picked_ids.size(), 1, "AI picks a card when options exist")
	var score_decline: int = LaunchDecisionsScript.decision_response_score(view, 0, decision, {"instance_ids": []})
	var score_unit: int = LaunchDecisionsScript.decision_response_score(
		view, 0, decision, {"instance_ids": [int(picked_ids[0])]}
	)
	assert_greater(score_unit, score_decline)
	var opponent_view: Dictionary = engine.get_player_view(1)
	assert_ne(
		str(HeuristicBotScript.choose_action(opponent_view, legal, 1).get("type", "")),
		"answer_decision",
		"non-owner AI has no answer action for opponent's private deck decision"
	)


func test_ai_effect_scoring_for_look_search_mill_is_view_only_and_deterministic() -> void:
	var view := {
		"you":
		{
			"seat": 0,
			"zones":
			{
				"deck": {"count": 6, "cards": []},
				"battlefield": {"count": 0, "cards": []},
				"hand": {"count": 0, "cards": []},
			},
		},
		"players":
		[
			{
				"seat": 0,
				"status": 0,
				"zones": {"deck": {"count": 6, "cards": []}, "battlefield": {"count": 0, "cards": []}},
			},
			{
				"seat": 1,
				"status": 0,
				"zones": {"deck": {"count": 6, "cards": []}, "battlefield": {"count": 0, "cards": []}},
			},
		],
	}
	var look_score: int = HeuristicBotScript._score_effect(
		view, 0, {"op": "look_top_select", "count": 3, "take": 1}, {}
	)
	var search_score: int = HeuristicBotScript._score_effect(view, 0, {"op": "search_deck", "take": 1}, {})
	var mill_score: int = HeuristicBotScript._score_effect(view, 0, {"op": "mill_cards", "count": 2}, {})
	assert_greater(look_score, 0, "look_top_select is positive in AI scoring")
	assert_greater(search_score, 0, "search_deck is positive in AI scoring")
	assert_less(mill_score, 0, "self-mill is a mild risk in AI scoring")
	var view_b: Dictionary = view.duplicate(true)
	(view_b["you"]["zones"]["deck"] as Dictionary)["cards"] = [{"instance_id": 999, "card_id": "HIDDEN_FROM_AI_SCORE"}]
	assert_eq(
		HeuristicBotScript._score_effect(view, 0, {"op": "search_deck", "take": 1}, {}),
		HeuristicBotScript._score_effect(view_b, 0, {"op": "search_deck", "take": 1}, {}),
		"AI effect scoring ignores hidden deck card identities"
	)
