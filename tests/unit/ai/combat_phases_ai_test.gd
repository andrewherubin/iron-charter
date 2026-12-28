extends "res://tests/framework/test_case.gd"
## AI behavior for Post-Combat Development and simultaneous defender block submissions.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func _engine(player_count: int = 2) -> GameEngine:
	var players: Array = []
	for i in range(player_count):
		(
			players
			. append(
				{
					"name": "P%d" % (i + 1),
					"primary_faction": ["industry", "military", "commerce"][i % 3],
					"leader_config":
					{
						"card_id": "ai_leader",
						"name": "AI Leader",
						"kind": "leader",
						"factions": ["industry"],
						"cost": {"generic": 99, "pips": {}},
						"power": 1,
						"toughness": 1,
					},
					"deck_config": [],
				}
			)
		)
	var engine = (
		GameEngineScript
		. create_match(
			{
				"match_id": "ai_phases",
				"seed": 11,
				"first_player_seat": 0,
				"rules_mode": "reset",
				"starting_life": 24,
				"second_player_bonus_capacity_turns": 0,
				"second_player_first_turn_extra_draw": 0,
				"players": players,
			}
		)
	)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	return engine


func _end(engine: GameEngine, actor: int = -1) -> void:
	var seat := actor if actor >= 0 else int(engine.state.active_seat)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": seat, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		),
		"end_phase should succeed for seat %d" % seat
	)


func _inject_hand(engine: GameEngine, seat: int, def: Dictionary) -> int:
	var iid := int(engine._create_card_instance(seat, def, "hand"))
	(engine.state.get_player(seat)["zones"]["hand"] as Array).append(iid)
	return iid


func _inject_unit(engine: GameEngine, seat: int, iid: int, power: int, toughness: int, faction: String) -> void:
	var created := int(
		(
			engine
			. _create_card_instance(
				seat,
				{
					"card_id": "u%d" % iid,
					"name": "U%d" % iid,
					"kind": "unit",
					"factions": [faction],
					"cost": {"generic": 0, "pips": {}},
					"power": power,
					"toughness": toughness,
				},
				"battlefield",
			)
		)
	)
	var card: Dictionary = engine.state.card_instances[str(created)]
	engine.state.card_instances.erase(str(created))
	card["instance_id"] = iid
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	engine.state.card_instances[str(iid)] = card
	(engine.state.get_player(seat)["zones"]["battlefield"] as Array).append(iid)


func test_heuristic_bot_takes_development_actions_in_post_combat_development() -> void:
	var engine := _engine(2)
	var hand_unit := _inject_hand(
		engine,
		0,
		{
			"card_id": "post_unit",
			"name": "Post Unit",
			"kind": "unit",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}},
			"power": 2,
			"toughness": 2,
		}
	)
	for _i in range(4):
		_end(engine, 0)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	var legal := LegalActionsScript.list_legal_actions(engine)
	var view := engine.get_player_view(0)
	assert_eq(int(view.get("phase", -1)), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	var chosen := HeuristicBotScript.choose_action(view, legal, 0)
	assert_true(legal.has(chosen), "chosen action is legal")
	assert_eq(str(chosen.get("type", "")), "deploy_unit", "bot should deploy in Post-Combat Development")
	assert_eq(int((chosen.get("payload", {}) as Dictionary).get("instance_id", -1)), hand_unit)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": chosen.get("payload", {}),
				}
			)
			. get("ok", false)
		),
		"chosen post-combat action is accepted"
	)
	assert_true(engine.state.get_player(0)["zones"]["battlefield"].has(hand_unit))
	var after := LegalActionsScript.list_legal_actions(engine)
	var next := HeuristicBotScript.choose_action(engine.get_player_view(0), after, 0)
	assert_eq(str(next.get("type", "")), "end_phase", "bot ends phase once no more actions are useful")


func test_heuristic_bot_submits_blocks_for_each_pending_simultaneous_defender_without_leaks() -> void:
	var engine := _engine(3)
	_inject_unit(engine, 0, 900, 2, 2, "industry")
	_inject_unit(engine, 0, 901, 2, 2, "industry")
	_inject_unit(engine, 1, 911, 1, 3, "military")
	_inject_unit(engine, 2, 912, 1, 3, "commerce")
	for _i in range(3):
		_end(engine, 0)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.COMBAT)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload":
					{
						"attackers":
						[
							{"instance_id": 900, "target_seat": 1},
							{"instance_id": 901, "target_seat": 2},
						]
					},
				}
			)
			. get("ok", false)
		)
	)
	# P2 acts first; P3 must not see P2's pending submission.
	var legal := LegalActionsScript.list_legal_actions(engine)
	var p2_action := HeuristicBotScript.choose_action(engine.get_player_view(1), legal, 1)
	assert_true(legal.has(p2_action), "P2 bot action is legal")
	assert_eq(int(p2_action.get("actor", -1)), 1)
	assert_true(str(p2_action.get("type", "")) in ["assign_blockers", "skip_blocks"])
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 1,
					"type": str(p2_action.get("type", "")),
					"payload": p2_action.get("payload", {}),
				}
			)
			. get("ok", false)
		),
		"P2 bot submission accepted"
	)
	var p3_view: Dictionary = engine.get_player_view(2)
	assert_true(
		(p3_view["pending_decision"]["block_submissions"] as Dictionary).is_empty(),
		"P3 AI view hides P2's submitted blocker choices"
	)
	assert_eq(str(p3_view["pending_decision"].get("step", "")), "blocks")
	var legal_b := LegalActionsScript.list_legal_actions(engine)
	var p3_action := HeuristicBotScript.choose_action(p3_view, legal_b, 2)
	assert_true(legal_b.has(p3_action), "P3 bot action is legal")
	assert_eq(int(p3_action.get("actor", -1)), 2)
	assert_true(str(p3_action.get("type", "")) in ["assign_blockers", "skip_blocks"])
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 2,
					"type": str(p3_action.get("type", "")),
					"payload": p3_action.get("payload", {}),
				}
			)
			. get("ok", false)
		),
		"P3 bot submission accepted and block set revealed"
	)
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve")
	assert_eq(int(engine.state.pending_decision.get("pending_defenders", []).size()), 0)
