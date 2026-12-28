extends "res://tests/framework/test_case.gd"
## Adversarial chooser routing (`selector.chooser: "opponent"`) tests.
## Covers controller-vs-opponent seat routing, resolution-time atomic targets,
## hidden-information projection, validation/rejection, auto-resolution,
## FFA/team seat resolution, AI response, serialization/hash determinism,
## v2 runtime chooser preservation, and unchanged controller chooser behavior.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const DecisionManagerScript = preload("res://src/core/decision_manager.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const SelectorResolverScript = preload("res://src/core/selector_resolver.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func _unit_card(card_id: String, props: Dictionary = {}) -> Dictionary:
	var card := {
		"card_id": card_id,
		"name": card_id.capitalize(),
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"effects": [],
		"abilities": [],
	}
	for key in props.keys():
		card[key] = props[key]
	return card


func _directive_card(effects: Array, card_id: String = "chooser_directive") -> Dictionary:
	return {
		"card_id": card_id,
		"name": "Chooser Directive",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 0,
		"toughness": 0,
		"effects": effects,
		"trigger": "",
		"may": false,
		"abilities": [],
	}


func _v2_directive_def(card_id: String, effects: Array, selectors: Dictionary) -> Dictionary:
	return {
		"schema_version": 2,
		"id": card_id,
		"name": card_id.capitalize(),
		"generation": "gen-01",
		"factions": ["industry"],
		"tier": "tier_1",
		"type": "directive",
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Test chooser directive.",
		"tags": ["test"],
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Resolve",
				"timing": "development",
				"selectors": selectors,
				"effects": effects,
			}
		],
	}


func _start_development(players: Array):
	var filler := _unit_card("chooser_filler")
	for player in players:
		var raw_deck = player.get("deck", [])
		if not (raw_deck is Array):
			raw_deck = []
		if (raw_deck as Array).is_empty():
			for _i in range(6):
				raw_deck.append(filler.duplicate(true))
		player["deck"] = raw_deck
		player["deck_config"] = raw_deck
	var config := {
		"match_id": "opponent_chooser_test",
		"seed": 17,
		"first_player_seat": 0,
		"players": players,
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false),
		"start match"
	)
	for _i in range(2):
		assert_true(
			(
				engine
				. submit_action(
					{
						"action_id": int(engine.state.next_action_id),
						"actor": 0,
						"type": "end_phase",
						"payload": {},
					}
				)
				. get("ok", false)
			),
			"advance to development"
		)
	return engine


func _two_player_engine(own_deck: Array, extra_config: Dictionary = {}):
	var players: Array = [
		{"name": "P1", "primary_faction": "industry", "deck": own_deck.duplicate(true)},
		{"name": "P2", "primary_faction": "military", "deck": [_unit_card("p2_filler")]},
	]
	for key in extra_config.keys():
		var value = extra_config[key]
		if key == "players":
			players = value
	return _start_development(players)


func _spawn(engine, seat: int, card_id: String, props: Dictionary = {}, ready: bool = true) -> int:
	var config := _unit_card(card_id, props)
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


func _put_hand_card(engine, seat: int, card_id: String, props: Dictionary = {}) -> int:
	var config := _unit_card(card_id, props)
	var iid: int = engine._create_card_instance(seat, config, "hand")
	engine.state.get_player(seat)["zones"]["hand"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "hand"
	card["face_up"] = false
	return iid


func _find_in_zone(engine, seat: int, card_id: String, zone: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get(zone, []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


func _play_directive(engine, card_id: String, actor: int = 0, targets: Variant = null) -> Dictionary:
	var iid := _find_in_zone(engine, actor, card_id, "hand")
	var payload := {"instance_id": iid, "payment": {}}
	if targets != null:
		payload["targets"] = targets
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "play_directive",
				"payload": payload,
			}
		)
	)


func _answer(engine, actor: int, decision_id: int, response: Dictionary) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "answer_decision",
				"payload": {"decision_id": decision_id, "response": response},
			}
		)
	)


func _answer_actions_for(engine, actor: int) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if (
			raw is Dictionary
			and str((raw as Dictionary).get("type", "")) == "answer_decision"
			and int((raw as Dictionary).get("actor", -1)) == actor
		):
			out.append(raw)
	return out


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _choose_hostile_directive() -> Dictionary:
	return _directive_card(
		[
			{
				"op": "choose",
				"selector":
				{
					"controller": "friendly",
					"zone": "battlefield",
					"kinds": ["unit"],
					"chooser": "opponent",
				},
				"min": 1,
				"max": 1,
				"prompt": "Opponent chooses a unit",
			},
			{
				"op": "modify_stats",
				"power": -1,
				"toughness": 0,
				"duration": "permanent",
				"target_from": "chosen",
			},
		],
		"opponent_choose_directive",
	)


func _atomic_opponent_target_runtime(controller: String = "friendly") -> Dictionary:
	return (
		ContentRuntimeScript
		. card_def_to_runtime(
			_v2_directive_def(
				"v2_atomic_chooser_directive",
				[{"op": "return_to_hand", "selector": "chosen_targets"}],
				{
					"chosen_targets":
					{
						"controller": controller,
						"zone": "battlefield",
						"kinds": ["unit"],
						"count": 1,
						"min": 1,
						"chooser": "opponent",
					}
				},
			)
		)
	)


func test_choose_node_routes_decision_to_opponent_and_controller_remains_actor() -> void:
	var engine = _two_player_engine([_choose_hostile_directive()])
	var own_a := _spawn(engine, 0, "own_unit_a")
	var own_b := _spawn(engine, 0, "own_unit_b")
	var play := _play_directive(engine, "opponent_choose_directive")
	assert_true(play.get("ok", false), "directive plays: %s" % str(play))
	var decision: Dictionary = DecisionManagerScript.active(engine)
	assert_false(decision.is_empty(), "opponent chooser decision is pending")
	assert_eq(str(decision.get("kind", "")), "choose_cards")
	assert_eq(int(decision.get("seat", -1)), 1, "opponent (seat 1), not controller, decides")
	assert_eq((decision.get("options", []) as Array).size(), 2)
	var requested := _events_of_type(play.get("events", []), "decision_requested")
	assert_eq(requested.size(), 1)
	assert_eq(int(((requested[0] as Dictionary).get("payload", {}) as Dictionary).get("seat", -1)), 1)
	assert_eq(_answer_actions_for(engine, 1).size(), 2, "opponent gets two legal answers")
	assert_eq(_answer_actions_for(engine, 0).size(), 0, "controller gets no answer action")
	# Owner projection carries options/responses; controller sees only the marker.
	var opp_view: Dictionary = engine.get_player_view(1)
	var opp_decision: Dictionary = (opp_view["pending_decisions"] as Array)[0]
	assert_eq(int(opp_decision.get("seat", -1)), 1)
	assert_eq((opp_decision.get("options", []) as Array).size(), 2)
	assert_eq((opp_decision.get("legal_responses", []) as Array).size(), 2)
	var controller_view: Dictionary = engine.get_player_view(0)
	var marker: Dictionary = (controller_view["pending_decisions"] as Array)[0]
	assert_eq(marker.keys().size(), 3, "controller sees only decision_id/kind/seat marker")
	assert_eq(int(marker.get("seat", -1)), 1)
	assert_false(marker.has("options"))
	assert_false(marker.has("legal_responses"))
	# Controller cannot answer; opponent resolves the choice.
	var wrong := _answer(engine, 0, int(decision.get("decision_id", 0)), {"instance_ids": [own_b]})
	assert_false(wrong.get("ok", true))
	assert_eq(str(wrong.get("error", "")), "NOT_DECISION_CONTROLLER")
	var answer := _answer(engine, 1, int(decision.get("decision_id", 0)), {"instance_ids": [own_b]})
	assert_true(answer.get("ok", false), "opponent answer resolves: %s" % str(answer))
	assert_true(DecisionManagerScript.active(engine).is_empty(), "decision clears")
	assert_eq(int(engine.state.card_instances[str(own_a)].get("power", 0)), 1, "unselected unit unchanged")
	assert_eq(
		int(engine.state.card_instances[str(own_b)].get("power", 0)), 0, "chosen unit modified by controller effect"
	)
	assert_eq(int(engine.state.card_instances[str(own_b)].get("toughness", 0)), 1)
	var resolved := _events_of_type(answer.get("events", []), "decision_resolved")
	assert_eq(resolved.size(), 1)
	var payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_eq(int(payload.get("seat", -1)), 1, "decision_resolved logs deciding seat")
	assert_false(bool(payload.get("auto", true)))


func test_atomic_resolution_target_routes_to_opponent_and_ignores_controller_target() -> void:
	var runtime := _atomic_opponent_target_runtime()
	var effects: Array = runtime.get("effects", [])
	assert_eq(
		str(((effects[0] as Dictionary).get("target", {}) as Dictionary).get("chooser", "")),
		"opponent",
		"v2 runtime target spec preserves chooser"
	)
	var engine = _two_player_engine([runtime])
	var own_a := _spawn(engine, 0, "own_target_a")
	var own_b := _spawn(engine, 0, "own_target_b")
	var play := _play_directive(engine, "v2_atomic_chooser_directive", 0, [{"instance_id": own_a}])
	assert_true(play.get("ok", false), "directive plays even with injected controller target: %s" % str(play))
	var decision: Dictionary = DecisionManagerScript.active(engine)
	assert_false(decision.is_empty(), "opponent target decision is pending")
	assert_eq(str(decision.get("kind", "")), "choose_targets")
	assert_eq(int(decision.get("seat", -1)), 1)
	assert_eq((decision.get("options", []) as Array).size(), 2)
	assert_eq(
		int((decision.get("context", {}) as Dictionary).get("controller_seat", -1)),
		0,
		"decision context records controller actor"
	)
	# Controller answer rejected; opponent chooses own_b (injected own_a was ignored).
	assert_eq(
		str(
			_answer(engine, 0, int(decision.get("decision_id", 0)), {"targets": [{"instance_id": own_b}]}).get(
				"error", ""
			)
		),
		"NOT_DECISION_CONTROLLER"
	)
	var answer := _answer(engine, 1, int(decision.get("decision_id", 0)), {"targets": [{"instance_id": own_b}]})
	assert_true(answer.get("ok", false), "opponent target answer resolves: %s" % str(answer))
	assert_true(
		engine.state.get_player(0)["zones"]["battlefield"].has(own_a),
		"controller's injected target stayed on battlefield"
	)
	assert_false(
		engine.state.get_player(0)["zones"]["battlefield"].has(own_b), "opponent-chosen target returned to hand"
	)
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(own_b), "chosen permanent moved to owner hand")


func test_hidden_hand_chooser_is_owner_only_and_controller_hand_fails_closed() -> void:
	var hand_choose := _directive_card(
		[
			{
				"op": "choose",
				"selector":
				{
					"controller": "opposing",
					"zone": "hand",
					"kinds": ["unit"],
					"chooser": "opponent",
				},
				"min": 1,
				"max": 1,
				"prompt": "Opponent chooses from their hand",
			},
			{"op": "gain_life", "amount": 1},
		],
		"opponent_hand_choose_directive",
	)
	var engine = _two_player_engine([hand_choose])
	var secret_a := _put_hand_card(engine, 1, "OPP_SECRET_HAND_A", {"name": "OPP_SECRET_NAME_A"})
	var _secret_b := _put_hand_card(engine, 1, "OPP_SECRET_HAND_B", {"name": "OPP_SECRET_NAME_B"})
	var play := _play_directive(engine, "opponent_hand_choose_directive")
	assert_true(play.get("ok", false), "directive plays: %s" % str(play))
	var decision: Dictionary = DecisionManagerScript.active(engine)
	assert_false(decision.is_empty(), "opponent's own hand choice prompts the opponent")
	assert_eq(int(decision.get("seat", -1)), 1)
	assert_eq((decision.get("options", []) as Array).size(), 3, "chooser sees their own hand candidates")
	var owner_json := JSON.stringify(GameStateScript.canonicalize(engine.get_player_view(1)))
	assert_true(owner_json.contains("OPP_SECRET_HAND_A"), "owner sees own hand option identity")
	var controller_json := JSON.stringify(GameStateScript.canonicalize(engine.get_player_view(0)))
	assert_false(controller_json.contains("OPP_SECRET_HAND"), "controller must not see opponent hand identity")
	assert_false(controller_json.contains("OPP_SECRET_NAME"), "controller must not see opponent hand name")
	assert_false(controller_json.contains("legal_responses"), "controller must not see legal responses")
	assert_false(controller_json.contains("resolution_frames"), "controller never sees resolution frames")
	var answer := _answer(engine, 1, int(decision.get("decision_id", 0)), {"instance_ids": [secret_a]})
	assert_true(answer.get("ok", false), "opponent hand answer resolves: %s" % str(answer))
	assert_true(DecisionManagerScript.active(engine).is_empty())
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 31, "controller's follow-up effect resolved after answer")
	# Controller's own hidden hand chosen by opponent must fail closed (no leak/prompt).
	var own_hand_choose := _directive_card(
		[
			{
				"op": "choose",
				"selector":
				{
					"controller": "friendly",
					"zone": "hand",
					"kinds": ["unit"],
					"chooser": "opponent",
				},
				"min": 1,
				"max": 1,
			}
		],
		"controller_hand_choose_directive",
	)
	var engine2 = _two_player_engine([own_hand_choose])
	var _controller_secret := _put_hand_card(engine2, 0, "CTRL_SECRET_HAND", {"name": "CTRL_SECRET_NAME"})
	var play2 := _play_directive(engine2, "controller_hand_choose_directive")
	assert_true(play2.get("ok", false), "directive plays: %s" % str(play2))
	assert_true(
		DecisionManagerScript.active(engine2).is_empty(), "controller-hidden-hand chooser fails closed without prompt"
	)
	var p2_json := JSON.stringify(GameStateScript.canonicalize(engine2.get_player_view(1)))
	assert_false(
		p2_json.contains("CTRL_SECRET_HAND"), "opponent chooser must not receive controller hidden hand identity"
	)
	assert_false(p2_json.contains("CTRL_SECRET_NAME"), "opponent chooser must not receive controller hidden hand name")
	var resolved := _events_of_type(play2.get("events", []), "decision_resolved")
	assert_eq(resolved.size(), 1, "failed mandatory empty decision is logged")
	var failed_payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_true(bool(failed_payload.get("failed", false)))


func test_validation_rejections_no_mutation_and_deterministic_responses() -> void:
	var engine = _two_player_engine([_choose_hostile_directive()])
	var own_a := _spawn(engine, 0, "own_unit_a")
	var own_b := _spawn(engine, 0, "own_unit_b")
	assert_true(_play_directive(engine, "opponent_choose_directive").get("ok", false))
	var decision: Dictionary = DecisionManagerScript.active(engine)
	var decision_id := int(decision.get("decision_id", 0))
	var hash_before: String = engine.state.state_hash()
	var next_id_before := int(engine.state.next_action_id)
	var action_list_a := JSON.stringify(_answer_actions_for(engine, 1))
	var action_list_b := JSON.stringify(_answer_actions_for(engine, 1))
	assert_eq(action_list_a, action_list_b, "legal response ordering is deterministic")
	# Options are sorted by instance id.
	var option_ids: Array = []
	for raw_option in decision.get("options", []):
		option_ids.append(int((raw_option as Dictionary).get("instance_id", -1)))
	assert_eq(option_ids, [own_a, own_b], "options sorted by instance id")
	var wrong_seat := _answer(engine, 0, decision_id, {"instance_ids": [own_a]})
	assert_eq(str(wrong_seat.get("error", "")), "NOT_DECISION_CONTROLLER")
	var stale := _answer(engine, 1, decision_id + 99, {"instance_ids": [own_a]})
	assert_eq(str(stale.get("error", "")), "DECISION_STALE")
	var invalid_option := _answer(engine, 1, decision_id, {"instance_ids": [99999]})
	assert_eq(str(invalid_option.get("error", "")), "INVALID_DECISION_RESPONSE")
	var duplicate_selection := _answer(engine, 1, decision_id, {"instance_ids": [own_a, own_a]})
	assert_eq(str(duplicate_selection.get("error", "")), "INVALID_DECISION_RESPONSE")
	var wrong_shape := _answer(engine, 1, decision_id, {"targets": [{"instance_id": own_a}]})
	assert_eq(str(wrong_shape.get("error", "")), "INVALID_DECISION_RESPONSE")
	var blocked := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
	)
	assert_eq(str(blocked.get("error", "")), "PENDING_DECISION")
	assert_eq(engine.state.state_hash(), hash_before, "rejections do not mutate state")
	assert_eq(engine.state.next_action_id, next_id_before, "rejected actions do not consume action id")
	var valid := _answer(engine, 1, decision_id, {"instance_ids": [own_a]})
	assert_true(valid.get("ok", false), "valid answer resolves: %s" % str(valid))
	var hash_after: String = engine.state.state_hash()
	var duplicate_answer := _answer(engine, 1, decision_id, {"instance_ids": [own_a]})
	assert_eq(str(duplicate_answer.get("error", "")), "DECISION_ALREADY_ANSWERED")
	var no_pending := _answer(engine, 1, decision_id + 1, {"instance_ids": [own_a]})
	assert_eq(str(no_pending.get("error", "")), "NO_PENDING_DECISION")
	assert_eq(engine.state.state_hash(), hash_after, "duplicate/no-pending rejections do not mutate state")


func test_singleton_and_empty_chooser_routing_matches_existing_auto_resolution() -> void:
	var engine = _two_player_engine([_atomic_opponent_target_runtime()])
	var only := _spawn(engine, 0, "only_unit")
	var play := _play_directive(engine, "v2_atomic_chooser_directive")
	assert_true(play.get("ok", false), "directive plays: %s" % str(play))
	assert_true(DecisionManagerScript.active(engine).is_empty(), "mandatory singleton auto-resolves without prompt")
	assert_true(
		not engine.state.get_player(0)["zones"]["battlefield"].has(only), "auto-selected target returned to hand"
	)
	var events: Array = play.get("events", [])
	assert_true(_events_of_type(events, "decision_requested").is_empty(), "singleton does not prompt")
	var resolved := _events_of_type(events, "decision_resolved")
	assert_eq(resolved.size(), 1)
	var payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_true(bool(payload.get("auto", false)))
	assert_eq(int(payload.get("seat", -1)), 1, "auto-resolution logs routed deciding seat")
	# No legal targets -> mandatory auto-fails without prompt.
	var engine2 = _two_player_engine([_atomic_opponent_target_runtime()])
	var play2 := _play_directive(engine2, "v2_atomic_chooser_directive")
	assert_true(play2.get("ok", false), "directive with no legal target resolves as failed: %s" % str(play2))
	assert_true(DecisionManagerScript.active(engine2).is_empty())
	var failed := _events_of_type(play2.get("events", []), "decision_resolved")
	assert_eq(failed.size(), 1)
	assert_true(bool(((failed[0] as Dictionary).get("payload", {}) as Dictionary).get("failed", false)))


func test_mid_decision_serialization_hash_and_replay_determinism() -> void:
	var hashes_mid: Array = []
	var hashes_final: Array = []
	for _run in range(2):
		var engine = _two_player_engine([_atomic_opponent_target_runtime()])
		var own_a := _spawn(engine, 0, "own_target_a")
		var own_b := _spawn(engine, 0, "own_target_b")
		assert_true(_play_directive(engine, "v2_atomic_chooser_directive").get("ok", false))
		var decision: Dictionary = DecisionManagerScript.active(engine)
		assert_eq(int(decision.get("seat", -1)), 1)
		var hash_mid: String = engine.state.state_hash()
		var cloned = engine.state.clone()
		assert_eq(cloned.state_hash(), hash_mid, "clone preserves routed pending hash")
		var restored = GameEngineScript.deserialize(engine.serialize())
		assert_eq(restored.state.state_hash(), hash_mid, "serialize/deserialize preserves routed pending hash")
		assert_eq(
			int(DecisionManagerScript.active(restored).get("seat", -1)),
			1,
			"deserialized pending decision keeps deciding seat"
		)
		var json_restored = GameEngineScript.deserialize(JSON.parse_string(JSON.stringify(engine.serialize())))
		assert_eq(json_restored.state.state_hash(), hash_mid, "JSON round-trip preserves routed pending hash")
		for candidate in [engine, restored, json_restored]:
			var answer := _answer(
				candidate, 1, int(decision.get("decision_id", 0)), {"targets": [{"instance_id": own_b}]}
			)
			assert_true(answer.get("ok", false), "post-round-trip answer resolves: %s" % str(answer))
		assert_eq(engine.state.state_hash(), restored.state.state_hash(), "original/restored finish identically")
		assert_eq(engine.state.state_hash(), json_restored.state.state_hash(), "JSON finish identical")
		assert_true(engine.state.resolution_frames.is_empty(), "frames clear after routed answer")
		assert_false(engine.state.get_player(0)["zones"]["battlefield"].has(own_b))
		assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(own_a))
		hashes_mid.append(hash_mid)
		hashes_final.append(engine.state.state_hash())
	assert_eq(hashes_mid[0], hashes_mid[1], "mid-decision hash deterministic across runs")
	assert_eq(hashes_final[0], hashes_final[1], "final hash deterministic across runs")


func test_ffa_and_team_seat_resolution_is_team_aware_and_deterministic() -> void:
	var ffa_runtime := _atomic_opponent_target_runtime("opposing")
	var ffa_players: Array = [
		{"name": "P1", "primary_faction": "industry", "deck": [ffa_runtime.duplicate(true)]},
		{"name": "P2", "primary_faction": "military", "deck": [_unit_card("p2_filler")]},
		{"name": "P3", "primary_faction": "commerce", "deck": [_unit_card("p3_filler")]},
	]
	var ffa = _two_player_engine([], {"players": ffa_players})
	_spawn(ffa, 2, "p3_a")
	_spawn(ffa, 2, "p3_b")
	assert_true(_play_directive(ffa, "v2_atomic_chooser_directive").get("ok", false))
	var ffa_decision: Dictionary = DecisionManagerScript.active(ffa)
	assert_eq(int(ffa_decision.get("seat", -1)), 2, "unique opposing candidate controller decides in FFA")
	assert_eq(_answer_actions_for(ffa, 2).size(), 2)
	assert_eq(_answer_actions_for(ffa, 0).size(), 0)
	assert_eq(_answer_actions_for(ffa, 1).size(), 0)
	# Direct resolver semantics: explicit target, unique candidate controller, deterministic fallback.
	var state = ffa.state
	var opposing_units := {
		"controller": "opposing",
		"zone": "battlefield",
		"kinds": ["unit"],
		"chooser": "opponent",
	}
	assert_eq(
		SelectorResolverScript.resolve_chooser_seat(state, 0, opposing_units), 2, "unique opposing card controller"
	)
	assert_eq(
		SelectorResolverScript.resolve_chooser_seat(state, 0, opposing_units, {"target_opponent_seat": 1}),
		1,
		"explicit target opponent seat wins"
	)
	var _seat1_unit := _spawn(ffa, 1, "p1_late_unit")
	assert_eq(
		SelectorResolverScript.resolve_chooser_seat(state, 0, opposing_units),
		1,
		"multi-opponent candidates fall back to first living opponent seat order"
	)
	# Team-aware: seat 2 is controller's teammate and is never routed as an opponent.
	var teams_runtime := _atomic_opponent_target_runtime()
	var team_players: Array = [
		{"name": "P1", "primary_faction": "industry", "team": "A", "deck": [teams_runtime.duplicate(true)]},
		{"name": "P2", "primary_faction": "military", "team": "B", "deck": [_unit_card("p2_filler")]},
		{"name": "P3", "primary_faction": "commerce", "team": "A", "deck": [_unit_card("p3_filler")]},
		{"name": "P4", "primary_faction": "government", "team": "B", "deck": [_unit_card("p4_filler")]},
	]
	var team_engine = _two_player_engine([], {"players": team_players})
	var team_state = team_engine.state
	var teammate_units := {
		"controller": "friendly",
		"zone": "battlefield",
		"kinds": ["unit"],
		"chooser": "opponent",
	}
	_spawn(team_engine, 2, "teammate_unit")
	assert_eq(
		SelectorResolverScript.resolve_chooser_seat(team_state, 0, teammate_units),
		1,
		"teammate never chosen as opponent"
	)
	assert_eq(
		SelectorResolverScript.resolve_chooser_seat(team_state, 0, teammate_units, {"target_opponent_seat": 2}),
		1,
		"teammate target is ignored for opponent chooser; falls back to opposing team"
	)
	assert_eq(
		SelectorResolverScript.resolve_chooser_seat(team_state, 0, teammate_units, {"target_opponent_seat": 3}),
		3,
		"explicit opposing-team target seat is honored"
	)


func test_ai_opponent_decides_and_controller_ai_cannot_answer() -> void:
	var engine = _two_player_engine([_atomic_opponent_target_runtime()])
	var low := _spawn(engine, 0, "unit_low", {"power": 1, "toughness": 1})
	var high := _spawn(engine, 0, "unit_high", {"power": 3, "toughness": 3})
	assert_true(_play_directive(engine, "v2_atomic_chooser_directive").get("ok", false))
	var decision: Dictionary = DecisionManagerScript.active(engine)
	assert_eq(int(decision.get("seat", -1)), 1)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var controller_view: Dictionary = engine.get_player_view(0)
	var controller_pick: Dictionary = HeuristicBotScript.choose_action(controller_view, legal, 0)
	assert_true(
		str(controller_pick.get("type", "")) != "answer_decision", "controller AI must not answer opponent's decision"
	)
	var opponent_view: Dictionary = engine.get_player_view(1)
	var picked: Dictionary = HeuristicBotScript.choose_action(opponent_view, legal, 1)
	var picked_again: Dictionary = HeuristicBotScript.choose_action(opponent_view, legal, 1)
	assert_eq(str(picked.get("type", "")), "answer_decision", "opponent AI answers routed decision")
	assert_eq(int(picked.get("actor", -1)), 1)
	assert_eq(JSON.stringify(picked), JSON.stringify(picked_again), "opponent AI choice is deterministic")
	var response: Dictionary = (picked.get("payload", {}) as Dictionary).get("response", {})
	assert_eq(
		response, {"targets": [{"instance_id": high}]}, "AI chooses the higher-value enemy unit to return to hand"
	)
	var action := picked.duplicate(true)
	action["action_id"] = int(engine.state.next_action_id)
	var result := engine.submit_action(action)
	assert_true(result.get("ok", false), "AI answer resolves: %s" % str(result))
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(high), "AI-chosen unit returned to hand")
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(low), "lower-value unit stayed")


func test_controller_chooser_default_and_explicit_are_unchanged() -> void:
	for extra_selector in [{}, {"chooser": "controller"}]:
		var selector := {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"]}
		for key in extra_selector.keys():
			selector[key] = extra_selector[key]
		var directive := _directive_card(
			[
				{
					"op": "choose",
					"selector": selector,
					"min": 1,
					"max": 1,
					"prompt": "Controller chooses opposing unit",
				},
				{
					"op": "modify_stats",
					"power": -1,
					"toughness": 0,
					"duration": "permanent",
					"target_from": "chosen",
				},
			],
			"controller_choose_directive",
		)
		var engine = _two_player_engine([directive])
		var opp_a := _spawn(engine, 1, "opp_unit_a")
		var _opp_b := _spawn(engine, 1, "opp_unit_b")
		assert_true(_play_directive(engine, "controller_choose_directive").get("ok", false))
		var decision: Dictionary = DecisionManagerScript.active(engine)
		assert_eq(int(decision.get("seat", -1)), 0, "default/controller chooser still asks controller")
		assert_eq(_answer_actions_for(engine, 0).size(), 2)
		var wrong := _answer(engine, 1, int(decision.get("decision_id", 0)), {"instance_ids": [opp_a]})
		assert_eq(str(wrong.get("error", "")), "NOT_DECISION_CONTROLLER")
		var answer := _answer(engine, 0, int(decision.get("decision_id", 0)), {"instance_ids": [opp_a]})
		assert_true(answer.get("ok", false))
		assert_eq(int(engine.state.card_instances[str(opp_a)].get("power", 1)), 0)


func test_v2_runtime_preserves_chooser_for_atomic_and_ast_choose() -> void:
	var atomic_runtime := _atomic_opponent_target_runtime()
	var atomic_effect: Dictionary = (atomic_runtime.get("effects", []) as Array)[0]
	assert_eq(
		str((atomic_effect.get("target", {}) as Dictionary).get("chooser", "")),
		"opponent",
		"atomic v2 selector chooser preserved into runtime target spec"
	)
	var choose_runtime := (
		ContentRuntimeScript
		. card_def_to_runtime(
			_v2_directive_def(
				"v2_ast_chooser_directive",
				[
					{"op": "choose", "selector": "opponent_chooses", "min": 1, "max": 1},
					{"op": "gain_life", "amount": 1},
				],
				{
					"opponent_chooses":
					{
						"controller": "friendly",
						"zone": "battlefield",
						"kinds": ["unit"],
						"chooser": "opponent",
					}
				},
			)
		)
	)
	var choose_effect: Dictionary = (choose_runtime.get("effects", []) as Array)[0]
	assert_eq(str(choose_effect.get("op", "")), "choose")
	assert_eq(
		str((choose_effect.get("selector", {}) as Dictionary).get("chooser", "")),
		"opponent",
		"AST choose v2 selector chooser preserved into runtime selector"
	)
	var engine = _two_player_engine([choose_runtime])
	var _unit_a := _spawn(engine, 0, "own_unit_a")
	var _unit_b := _spawn(engine, 0, "own_unit_b")
	assert_true(_play_directive(engine, "v2_ast_chooser_directive").get("ok", false))
	var decision: Dictionary = DecisionManagerScript.active(engine)
	assert_eq(str(decision.get("kind", "")), "choose_cards")
	assert_eq(int(decision.get("seat", -1)), 1)
