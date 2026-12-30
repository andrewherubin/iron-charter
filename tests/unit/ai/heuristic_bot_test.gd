extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const RngScript = preload("res://src/core/rng.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const RandomBotScript = preload("res://src/ai/random_bot.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")


func _unit_def(
	card_id: String, faction: String, power: int, toughness: int, generic: int = 0, pips: Dictionary = {}
) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": generic, "pips": pips},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


func _dual_def(card_id: String, generic: int, pips: Dictionary) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": ["industry", "military"],
		"cost": {"generic": generic, "pips": pips},
		"power": 1,
		"toughness": 1,
		"abilities": [],
	}


func _deck_of(card_def: Dictionary, count: int) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(card_def.duplicate(true))
	return deck


func _filler_deck(faction: String, count: int = 8) -> Array:
	return _deck_of(_unit_def("filler_%s" % faction, faction, 1, 1, 0), count)


func _leader_def(faction: String) -> Dictionary:
	return {
		"card_id": "leader_%s" % faction,
		"name": "Test Leader",
		"kind": "leader",
		"factions": [faction],
		"cost": {"generic": 9, "pips": {}},
		"power": 4,
		"toughness": 4,
		"abilities": [],
	}


func _operation_def(card_id: String, trigger: String, effects: Array) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": trigger,
		"may": true,
		"effects": effects,
	}


func _directive_def(card_id: String, effects: Array) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": effects,
	}


func _three_player_config(p1_card: Dictionary, p1_count: int) -> Dictionary:
	return {
		"match_id": "mechanic_ai",
		"seed": 13,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": _deck_of(p1_card, p1_count),
				"leader_config": _leader_def("industry"),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": _filler_deck("military", 20),
				"leader_config": _leader_def("military"),
			},
			{
				"name": "P3",
				"primary_faction": "commerce",
				"deck_config": _filler_deck("commerce", 20),
				"leader_config": _leader_def("commerce"),
			},
		],
	}


func _base_config(p1_deck: Array, p2_deck: Array) -> Dictionary:
	return {
		"match_id": "ai_test",
		"seed": 7,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"secondary_faction": "military",
				"deck_config": p1_deck,
				"leader_config": _leader_def("industry"),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": p2_deck,
				"leader_config": _leader_def("military"),
			},
		],
	}


func _started_engine(p1_deck: Array, p2_deck: Array) -> GameEngineScript:
	var engine = GameEngineScript.create_match(_base_config(p1_deck, p2_deck))
	var result = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(result.get("ok", false), "match should start: %s" % str(result))
	return engine


func _content_engine() -> GameEngineScript:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	var deck1: Dictionary = ContentDBScript.load_starter_deck("industry")
	var deck2: Dictionary = ContentDBScript.load_starter_deck("military")
	var built: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": deck1}, {"name": "P2", "deck_def": deck2}],
		content,
		{"match_id": "ai_heur", "seed": 5}
	)
	assert_true(built.get("ok", false), "match config should build: %s" % str(built.get("error", "")))
	var engine = GameEngineScript.create_match(built["config"])
	var started = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(started.get("ok", false), "match should start: %s" % str(started))
	return engine


func _end_phase(engine: GameEngineScript, actor: int) -> void:
	var result = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": actor, "type": "end_phase", "payload": {}}
	)
	assert_true(result.get("ok", false), "end_phase failed for seat %d: %s" % [actor, str(result)])


func _to_development(engine: GameEngineScript) -> void:
	_end_phase(engine, 0)
	_end_phase(engine, 0)


func _to_combat(engine: GameEngineScript) -> void:
	_end_phase(engine, 0)
	_end_phase(engine, 0)
	_end_phase(engine, 0)


func _acting_seat(engine: GameEngineScript) -> int:
	var pending: Dictionary = engine.state.pending_decision
	if pending.is_empty():
		return int(engine.state.active_seat)
	var pending_type := str(pending.get("type", ""))
	if pending_type == "operation_trigger" or pending_type == "ability_trigger":
		return int(pending.get("seat", -1))
	if pending_type == "trigger_order":
		return int(pending.get("seat", engine.state.active_seat))
	if pending_type == "combat":
		if str(pending.get("step", "")) == "blocks":
			var defenders: Array = pending.get("pending_defenders", [])
			if not defenders.is_empty():
				return int(defenders[0])
		return int(pending.get("attacker_seat", -1))
	return int(engine.state.active_seat)


func _unit_instance(
	instance_id: int, seat: int, power: int, toughness: int, card_id: String = "u", abilities: Array = []
) -> Dictionary:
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
		"abilities": abilities.duplicate(true),
	}


func _inject_battlefield_unit(
	engine: GameEngineScript, seat: int, instance_id: int, power: int, toughness: int, abilities: Array = []
) -> void:
	engine.state.card_instances[str(instance_id)] = _unit_instance(
		instance_id, seat, power, toughness, "u%d" % instance_id, abilities
	)
	engine.state.get_player(seat)["zones"]["battlefield"].append(instance_id)


func _inject_graveyard_unit(engine: GameEngineScript, seat: int, instance_id: int) -> void:
	var card := _unit_instance(instance_id, seat, 1, 1, "gy%d" % instance_id)
	card["zone"] = "graveyard"
	engine.state.card_instances[str(instance_id)] = card
	engine.state.get_player(seat)["zones"]["graveyard"].append(instance_id)


func _attack_action(attacker_id: int) -> Dictionary:
	return {
		"attackers": [{"instance_id": attacker_id, "target_seat": 1}],
	}


func _setup_block_decision(
	attacker_power: int, attacker_toughness: int, blocker_power: int, blocker_toughness: int, defender_life: int = 30
) -> GameEngineScript:
	var engine := _started_engine([], [])
	_inject_battlefield_unit(engine, 0, 900, attacker_power, attacker_toughness)
	_inject_battlefield_unit(engine, 1, 950, blocker_power, blocker_toughness)
	engine.state.get_player(1)["life"] = defender_life
	_to_combat(engine)
	var result = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": _attack_action(900),
			}
		)
	)
	assert_true(result.get("ok", false), "declare attackers should succeed: %s" % str(result))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "combat")
	assert_eq(str(engine.state.pending_decision.get("step", "")), "blocks")
	return engine


func _choose_for(engine: GameEngineScript, seat: int) -> Dictionary:
	var legal := LegalActionsScript.list_legal_actions(engine)
	var view := engine.get_player_view(seat)
	return {"action": HeuristicBotScript.choose_action(view, legal, seat), "legal": legal}


func test_heuristic_returns_legal_action_deterministically() -> void:
	var engine := _content_engine()
	_to_development(engine)
	var legal := LegalActionsScript.list_legal_actions(engine)
	var view := engine.get_player_view(0)
	var first := HeuristicBotScript.choose_action(view, legal, 0)
	var second := HeuristicBotScript.choose_action(view, legal, 0)
	assert_false(first.is_empty(), "heuristic should choose an action in development")
	assert_true(legal.has(first), "chosen action must be legal")
	assert_eq(int(first.get("actor", -1)), 0)
	assert_eq(JSON.stringify(first), JSON.stringify(second), "heuristic must be deterministic")
	var submitted := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": int(first.get("actor", -1)),
				"type": str(first.get("type", "")),
				"payload": first.get("payload", {}),
			}
		)
	)
	assert_true(submitted.get("ok", false), "chosen action should be accepted: %s" % str(submitted))


func test_heuristic_replays_seeded_opening_turns_deterministically() -> void:
	var engine_a := _content_engine()
	var engine_b := _content_engine()
	var actions_taken := 0
	for _step in range(40):
		if engine_a.state.game_over or engine_b.state.game_over:
			break
		var seat_a := _acting_seat(engine_a)
		var seat_b := _acting_seat(engine_b)
		assert_eq(seat_a, seat_b, "replay driver should select same seat")
		var legal_a := LegalActionsScript.list_legal_actions(engine_a)
		var legal_b := LegalActionsScript.list_legal_actions(engine_b)
		var chosen_a := HeuristicBotScript.choose_action(engine_a.get_player_view(seat_a), legal_a, seat_a)
		var chosen_b := HeuristicBotScript.choose_action(engine_b.get_player_view(seat_b), legal_b, seat_b)
		assert_false(chosen_a.is_empty(), "heuristic must act for acting seat %d" % seat_a)
		assert_true(legal_a.has(chosen_a), "heuristic action must be legal")
		assert_eq(JSON.stringify(chosen_a), JSON.stringify(chosen_b), "replay must match")
		for engine in [engine_a, engine_b]:
			var action := chosen_a.duplicate(true)
			action["action_id"] = int(engine.state.next_action_id)
			var result = engine.submit_action(action)
			assert_true(result.get("ok", false), "submitted action should be accepted: %s" % str(result))
		actions_taken += 1
	assert_greater(actions_taken, 10, "heuristic should take multiple actions")
	assert_eq(engine_a.state.state_hash(), engine_b.state.state_hash(), "replay state hashes must match")


func test_heuristic_processes_early_in_development() -> void:
	var engine := _started_engine(_deck_of(_unit_def("exp", "industry", 1, 1, 8), 8), _filler_deck("military"))
	_to_development(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen), "chosen action must be legal")
	assert_eq(str(chosen.get("type", "")), "process_card", "bot should process instead of ending phase")
	assert_eq(int(chosen.get("actor", -1)), 0)
	var payload: Dictionary = chosen.get("payload", {})
	assert_eq(str(payload.get("resource_faction", "")), "industry")
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	assert_true(hand.has(int(payload.get("instance_id", -1))), "processed card should be in hand")


func test_process_dual_faction_choice_matches_hand_demand() -> void:
	var dual := _dual_def("dual_exp", 9, {"military": 1})
	var engine := _started_engine(_deck_of(dual, 8), _filler_deck("military"))
	_to_development(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_eq(str(chosen.get("type", "")), "process_card")
	var payload: Dictionary = chosen.get("payload", {})
	assert_eq(
		str(payload.get("resource_faction", "")),
		"military",
		"dual-faction processing should pick faction needed by hand pips"
	)


func test_heuristic_avoids_processing_last_card_with_no_deck() -> void:
	var engine := _started_engine(_deck_of(_unit_def("exp", "industry", 1, 1, 8), 5), _filler_deck("military"))
	_to_development(engine)
	var p1 = engine.state.get_player(0)
	var hand: Array = p1["zones"]["hand"]
	assert_eq(hand.size(), 5)
	p1["zones"]["hand"] = [int(hand[0])]
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "end_phase", "bot should not empty last hand card with no deck")


func test_heuristic_deploys_unit_before_processing() -> void:
	var cheap := _unit_def("cheap", "industry", 2, 2, 0)
	var engine := _started_engine(_deck_of(cheap, 8), _filler_deck("military"))
	_to_development(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "deploy_unit", "bot should deploy a playable unit over processing")


func test_heuristic_declares_lethal_attack() -> void:
	var engine := _started_engine([], [])
	_inject_battlefield_unit(engine, 0, 800, 4, 4)
	engine.state.get_player(1)["life"] = 2
	_to_combat(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "declare_attackers")
	var attackers: Array = chosen.get("payload", {}).get("attackers", [])
	assert_eq(attackers.size(), 1)
	assert_eq(int(attackers[0].get("instance_id", -1)), 800)
	assert_eq(int(attackers[0].get("target_seat", -1)), 1)


func test_heuristic_declares_multi_attacker_lethal_combo() -> void:
	var engine := _started_engine([], [])
	_inject_battlefield_unit(engine, 0, 810, 2, 2)
	_inject_battlefield_unit(engine, 0, 811, 2, 2)
	engine.state.get_player(1)["life"] = 3
	_to_combat(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "declare_attackers")
	var attackers: Array = chosen.get("payload", {}).get("attackers", [])
	assert_eq(attackers.size(), 2, "bot should combine both attackers for lethal")
	for entry in attackers:
		assert_eq(int(entry.get("target_seat", -1)), 1)
		assert_true(int(entry.get("instance_id", -1)) in [810, 811])


func test_heuristic_avoids_suicidal_attack_into_ready_blocker() -> void:
	var engine := _started_engine([], [])
	_inject_battlefield_unit(engine, 0, 820, 1, 1)
	_inject_battlefield_unit(engine, 1, 830, 2, 2)
	_to_combat(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "end_phase", "suicidal attack into a blocker should be skipped")
	var even_engine := _started_engine([], [])
	_inject_battlefield_unit(even_engine, 0, 840, 2, 2)
	_inject_battlefield_unit(even_engine, 1, 850, 2, 2)
	_to_combat(even_engine)
	var even_picked := _choose_for(even_engine, 0)
	var even_chosen: Dictionary = even_picked["action"]
	assert_true((even_picked["legal"] as Array).has(even_chosen))
	assert_eq(str(even_chosen.get("type", "")), "declare_attackers", "equal-value trade should be initiated")
	var losing_engine := _started_engine([], [])
	_inject_battlefield_unit(losing_engine, 0, 860, 2, 2)
	_inject_battlefield_unit(losing_engine, 1, 870, 2, 1)
	_to_combat(losing_engine)
	var losing_picked := _choose_for(losing_engine, 0)
	var losing_chosen: Dictionary = losing_picked["action"]
	assert_true((losing_picked["legal"] as Array).has(losing_chosen))
	assert_eq(str(losing_chosen.get("type", "")), "end_phase", "trading a better body for a smaller one is skipped")


func test_heuristic_assigns_favorable_block() -> void:
	var engine := _setup_block_decision(2, 2, 3, 3)
	var picked := _choose_for(engine, 1)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "assign_blockers", "blocker that kills attacker should block")
	var assignments: Array = chosen.get("payload", {}).get("assignments", [])
	assert_eq(assignments.size(), 1)
	assert_eq(int(assignments[0].get("blocker_instance_id", -1)), 950)
	assert_eq(int(assignments[0].get("attacker_instance_id", -1)), 900)


func test_heuristic_skips_bad_block() -> void:
	var engine := _setup_block_decision(5, 5, 1, 1, 30)
	var picked := _choose_for(engine, 1)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "skip_blocks", "bot should keep a blocker rather than chump badly")
	assert_eq(int(chosen.get("actor", -1)), 1)


func test_heuristic_blocks_to_prevent_lethal() -> void:
	var engine := _setup_block_decision(5, 5, 1, 1, 3)
	var picked := _choose_for(engine, 1)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "assign_blockers", "bot must chump block to prevent lethal")
	var assignments: Array = chosen.get("payload", {}).get("assignments", [])
	assert_eq(assignments.size(), 1)
	assert_eq(int(assignments[0].get("blocker_instance_id", -1)), 950)
	assert_eq(int(assignments[0].get("attacker_instance_id", -1)), 900)


func _three_player_operation_config() -> Dictionary:
	var op := {
		"card_id": "op_zap",
		"name": "Zap",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"trigger": "turn_started",
		"may": true,
		"effects":
		[
			{
				"op": "deal_damage_to_player",
				"amount": 2,
				"target":
				{
					"scope": "any_player",
					"min": 1,
					"max": 1,
					"optional": false,
					"restrictions": [],
				},
			}
		],
	}
	return {
		"match_id": "op_ai",
		"seed": 11,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": _deck_of(op, 8)},
			{"name": "P2", "primary_faction": "military", "deck_config": _filler_deck("military", 8)},
			{"name": "P3", "primary_faction": "commerce", "deck_config": _filler_deck("commerce", 8)},
		],
	}


func test_heuristic_resolves_operation_trigger_toward_lethal_opponent() -> void:
	var engine = GameEngineScript.create_match(_three_player_operation_config())
	var started = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(started.get("ok", false), "three-player match should start: %s" % str(started))
	engine.state.get_player(0)["life"] = 2
	engine.state.get_player(1)["life"] = 10
	engine.state.get_player(2)["life"] = 2
	_to_development(engine)
	var op_id := int(engine.state.get_player(0)["zones"]["hand"][0])
	var set_result = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "set_operation",
				"payload": {"instance_id": op_id, "payment": {}},
			}
		)
	)
	assert_true(set_result.get("ok", false), "setting operation should succeed: %s" % str(set_result))
	for _i in range(16):
		_end_phase(engine, int(engine.state.active_seat))
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "resolve_operation")
	var targets: Array = chosen.get("payload", {}).get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(int(targets[0].get("seat", -1)), 2, "bot should target the lethal opponent")
	var resolved = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "resolve_operation",
				"payload": {"targets": targets},
			}
		)
	)
	assert_true(resolved.get("ok", false), "resolving operation should succeed: %s" % str(resolved))
	assert_eq(int(engine.state.get_player(2)["life"]), 0)
	assert_eq(int(engine.state.get_player(2)["status"]), 1, "lethal damage should eliminate target")


func test_heuristic_resolves_ability_trigger_toward_opposing_attacker() -> void:
	var engine := _started_engine(_filler_deck("industry", 8), _filler_deck("military", 8))
	_inject_battlefield_unit(engine, 0, 800, 2, 2)
	var zap_abilities := [
		{
			"kind": "triggered",
			"name": "Zap",
			"trigger": "attacked",
			"effects": [{"op": "deal_damage", "amount": 2, "target": {"scope": "any_unit"}}],
		}
	]
	_inject_battlefield_unit(engine, 1, 900, 2, 2, zap_abilities)
	_inject_battlefield_unit(engine, 1, 901, 1, 3)
	_to_combat(engine)
	var declared = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": _attack_action(800),
			}
		)
	)
	assert_true(declared.get("ok", false), "attack declaration should succeed: %s" % str(declared))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "ability_trigger")
	var picked := _choose_for(engine, 1)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "resolve_trigger")
	var targets: Array = chosen.get("payload", {}).get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(int(targets[0].get("instance_id", -1)), 800, "ability should target opposing attacker")
	var resolved = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "resolve_trigger",
				"payload": {"targets": targets},
			}
		)
	)
	assert_true(resolved.get("ok", false), "resolving trigger should succeed: %s" % str(resolved))
	assert_false(engine.state.get_player(0)["zones"]["battlefield"].has(800))
	assert_true(engine.state.get_player(0)["zones"]["graveyard"].has(800))


func test_heuristic_scores_core_mechanics_extensions() -> void:
	_check_token_only_operations()
	_check_shield_scoring()
	_check_targeted_debt()
	_check_each_debt()
	_check_pin_targets()
	_check_graveyard_recovery()


func _check_token_only_operations() -> void:
	var spare_parts := _operation_def(
		"spare_parts_test", "unit_destroyed", [{"op": "create_token", "token": "ind_worker_token", "count": 1}]
	)
	var counterattack := _operation_def(
		"counterattack_test", "attacked", [{"op": "create_token", "token": "mil_recruit_token", "count": 2}]
	)
	for card_def in [spare_parts, counterattack]:
		var engine := _started_engine([card_def], [])
		_to_development(engine)
		var picked := _choose_for(engine, 0)
		var chosen: Dictionary = picked["action"]
		assert_true((picked["legal"] as Array).has(chosen))
		assert_eq(
			str(chosen.get("type", "")),
			"set_operation",
			"token-only operation %s should be set" % str(card_def.get("card_id", ""))
		)
		var payload: Dictionary = chosen.get("payload", {})
		var set_card: Dictionary = engine.state.card_instances.get(str(int(payload.get("instance_id", -1))), {})
		assert_eq(str(set_card.get("card_id", "")), str(card_def.get("card_id", "")))
	var both := _started_engine([spare_parts, counterattack], [])
	_to_development(both)
	var picked_both := _choose_for(both, 0)
	var chosen_both: Dictionary = picked_both["action"]
	assert_true((picked_both["legal"] as Array).has(chosen_both))
	assert_eq(str(chosen_both.get("type", "")), "set_operation")
	var both_payload: Dictionary = chosen_both.get("payload", {})
	var chosen_card: Dictionary = both.state.card_instances.get(str(int(both_payload.get("instance_id", -1))), {})
	assert_eq(
		str(chosen_card.get("card_id", "")),
		"counterattack_test",
		"two-token Counterattack should outrank one-token Spare Parts"
	)


func _check_shield_scoring() -> void:
	var directive := _directive_def("shield_test", [{"op": "gain_shield", "amount": 2}])
	var engine := _started_engine([directive], [])
	_to_development(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "play_directive", "bot should play a Shield directive")
	var effect: Dictionary = {"op": "gain_shield", "amount": 1}
	var high_view := engine.get_player_view(0)
	high_view["players"][0]["life"] = 30
	high_view["players"][0]["shield"] = 0
	high_view["you"]["life"] = 30
	high_view["you"]["shield"] = 0
	var low_view := high_view.duplicate(true)
	low_view["players"][0]["life"] = 5
	low_view["you"]["life"] = 5
	var shielded_view := high_view.duplicate(true)
	shielded_view["players"][0]["shield"] = 30
	shielded_view["you"]["shield"] = 30
	var high_score: int = HeuristicBotScript._score_effect(high_view, 0, effect, {})
	var low_score: int = HeuristicBotScript._score_effect(low_view, 0, effect, {})
	var shielded_score: int = HeuristicBotScript._score_effect(shielded_view, 0, effect, {})
	assert_greater(low_score, high_score, "Shield should be worth more at low life")
	assert_greater(high_score, 0, "Shield should have positive defensive value")
	assert_greater(high_score, shielded_score, "large existing Shield should reduce marginal value")


func _check_targeted_debt() -> void:
	var op := _operation_def(
		"debt_raid",
		"turn_started",
		[
			{
				"op": "add_debt",
				"amount": 2,
				"target":
				{
					"scope": "any_opponent",
					"min": 1,
					"max": 1,
					"optional": false,
					"restrictions": [],
				},
			}
		]
	)
	var engine = GameEngineScript.create_match(_three_player_config(op, 20))
	var started = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(started.get("ok", false), "three-player match should start: %s" % str(started))
	engine.state.get_player(1)["resources"]["military"] = {"capacity": 3, "available": 3}
	engine.state.get_player(2)["resources"]["commerce"] = {"capacity": 1, "available": 1}
	_to_development(engine)
	var op_id := int(engine.state.get_player(0)["zones"]["hand"][0])
	var set_result = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "set_operation",
				"payload": {"instance_id": op_id, "payment": {}},
			}
		)
	)
	assert_true(set_result.get("ok", false), "setting operation should succeed: %s" % str(set_result))
	for _i in range(16):
		_end_phase(engine, int(engine.state.active_seat))
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "resolve_operation")
	var targets: Array = chosen.get("payload", {}).get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(
		int(targets[0].get("seat", -1)), 1, "bot should add Debt to the opponent with more payable primary capacity"
	)
	var resolved = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "resolve_operation",
				"payload": {"targets": targets},
			}
		)
	)
	assert_true(resolved.get("ok", false), "resolving Debt operation should succeed: %s" % str(resolved))
	assert_eq(int(engine.state.get_player(1)["debt"]), 2)
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "Debt is not direct life damage")
	assert_eq(int(engine.state.get_player(2)["debt"]), 0)


func _check_each_debt() -> void:
	var directive := _directive_def(
		"debt_spread",
		[
			{
				"op": "add_debt",
				"amount": 1,
				"target":
				{
					"scope": "any_opponent",
					"min": 0,
					"max": 6,
					"optional": false,
					"restrictions": [],
				},
				"each": true,
			}
		]
	)
	var engine = GameEngineScript.create_match(_three_player_config(directive, 5))
	var started = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(started.get("ok", false), "three-player match should start: %s" % str(started))
	_to_development(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "play_directive", "each Debt directive should be played")
	var submitted = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": str(chosen.get("type", "")),
				"payload": chosen.get("payload", {}),
			}
		)
	)
	assert_true(submitted.get("ok", false), "each Debt directive should resolve: %s" % str(submitted))
	assert_eq(int(engine.state.get_player(0)["debt"]), 0)
	assert_eq(int(engine.state.get_player(1)["debt"]), 1)
	assert_eq(int(engine.state.get_player(2)["debt"]), 1)


func _check_pin_targets() -> void:
	var directive := _directive_def(
		"pin_test",
		[
			{
				"op": "pin_unit",
				"target":
				{
					"scope": "any_unit",
					"min": 1,
					"max": 1,
					"optional": false,
					"restrictions": [],
				},
			}
		]
	)
	var engine := _started_engine([directive], [])
	_inject_battlefield_unit(engine, 0, 800, 4, 4)
	_inject_battlefield_unit(engine, 1, 900, 3, 3)
	_inject_battlefield_unit(engine, 1, 901, 1, 1)
	_to_development(engine)
	var picked := _choose_for(engine, 0)
	var chosen: Dictionary = picked["action"]
	assert_true((picked["legal"] as Array).has(chosen))
	assert_eq(str(chosen.get("type", "")), "play_directive")
	var targets: Array = chosen.get("payload", {}).get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(int(targets[0].get("instance_id", -1)), 900, "bot should pin the strongest opposing unit")
	engine.state.card_instances["900"]["pinned"] = true
	var picked_after := _choose_for(engine, 0)
	var chosen_after: Dictionary = picked_after["action"]
	assert_true((picked_after["legal"] as Array).has(chosen_after))
	assert_eq(str(chosen_after.get("type", "")), "play_directive")
	var targets_after: Array = chosen_after.get("payload", {}).get("targets", [])
	assert_eq(targets_after.size(), 1)
	assert_eq(
		int(targets_after[0].get("instance_id", -1)),
		901,
		"bot should skip an already pinned target for an unpinned opposing unit"
	)


func _check_graveyard_recovery() -> void:
	var directive := _directive_def("recover_test", [{"op": "recover_unit", "count": 1}])
	var engine := _started_engine([directive], [])
	_to_development(engine)
	var empty_picked := _choose_for(engine, 0)
	var empty_chosen: Dictionary = empty_picked["action"]
	assert_true((empty_picked["legal"] as Array).has(empty_chosen))
	assert_eq(
		str(empty_chosen.get("type", "")), "end_phase", "bot should not play recovery with no Unit in the graveyard"
	)
	_inject_graveyard_unit(engine, 0, 700)
	var filled_picked := _choose_for(engine, 0)
	var filled_chosen: Dictionary = filled_picked["action"]
	assert_true((filled_picked["legal"] as Array).has(filled_chosen))
	assert_eq(str(filled_chosen.get("type", "")), "play_directive", "bot should recover a Unit from the graveyard")
	var submitted = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": str(filled_chosen.get("type", "")),
				"payload": filled_chosen.get("payload", {}),
			}
		)
	)
	assert_true(submitted.get("ok", false), "recovery directive should resolve: %s" % str(submitted))
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(700))
	assert_false(engine.state.get_player(0)["zones"]["graveyard"].has(700))


func test_heuristic_never_concedes_when_another_action_exists() -> void:
	var engine := _started_engine([], [])
	var legal := LegalActionsScript.list_legal_actions(engine)
	var view := engine.get_player_view(0)
	var has_concede := false
	var has_end := false
	for action in legal:
		if int(action.get("actor", -1)) != 0:
			continue
		if str(action.get("type", "")) == "concede":
			has_concede = true
		if str(action.get("type", "")) == "end_phase":
			has_end = true
	assert_true(has_concede)
	assert_true(has_end)
	var chosen := HeuristicBotScript.choose_action(view, legal, 0)
	assert_ne(str(chosen.get("type", "")), "concede")
	assert_eq(str(chosen.get("type", "")), "end_phase")


func test_heuristic_concede_fallback_and_missing_seat_actions() -> void:
	var engine := _started_engine([], [])
	var view := engine.get_player_view(0)
	var only_concede := [{"actor": 0, "type": "concede", "payload": {}}]
	var chosen := HeuristicBotScript.choose_action(view, only_concede, 0)
	assert_eq(str(chosen.get("type", "")), "concede")
	var other_seat := [{"actor": 1, "type": "end_phase", "payload": {}}]
	assert_eq(HeuristicBotScript.choose_action(view, other_seat, 0), {})
	assert_eq(HeuristicBotScript.choose_action(view, [], 0), {})


func test_random_bot_deterministic_and_strictly_legal() -> void:
	var cheap := _unit_def("cheap", "industry", 2, 2, 0)
	var engine := _started_engine(_deck_of(cheap, 8), _filler_deck("military"))
	_to_development(engine)
	var legal := LegalActionsScript.list_legal_actions(engine)
	var view := engine.get_player_view(0)
	var rng_a = RngScript.new(98765)
	var rng_b = RngScript.new(98765)
	for _i in range(12):
		var pick_a := RandomBotScript.choose_action(view, legal, 0, rng_a)
		var pick_b := RandomBotScript.choose_action(view, legal, 0, rng_b)
		assert_false(pick_a.is_empty())
		assert_eq(JSON.stringify(pick_a), JSON.stringify(pick_b), "random bot must honor passed rng")
		assert_true(legal.has(pick_a), "random bot pick must be legal")
		assert_eq(int(pick_a.get("actor", -1)), 0)
		assert_ne(str(pick_a.get("type", "")), "concede")


func test_random_bot_excludes_concede_and_other_seats() -> void:
	var engine := _started_engine([], [])
	var view := engine.get_player_view(0)
	var legal := [
		{"actor": 0, "type": "concede", "payload": {}},
		{"actor": 1, "type": "end_phase", "payload": {}},
		{"actor": 0, "type": "end_phase", "payload": {}},
	]
	var rng = RngScript.new(7)
	var chosen := RandomBotScript.choose_action(view, legal, 0, rng)
	assert_eq(str(chosen.get("type", "")), "end_phase")
	assert_eq(int(chosen.get("actor", -1)), 0)
	var only_concede := [{"actor": 0, "type": "concede", "payload": {}}]
	assert_eq(RandomBotScript.choose_action(view, only_concede, 0, rng), {})
	assert_eq(RandomBotScript.choose_action(view, legal, 2, rng), {})


func test_player_view_exposes_own_doctrine_effects_only() -> void:
	var engine := _content_engine()
	var view: Dictionary = engine.get_player_view(0)
	var own_player: Dictionary = view.get("you", {}) if view.get("you", {}) is Dictionary else {}
	var own_doctrine: Dictionary = (
		own_player.get("doctrine", {}) if own_player.get("doctrine", {}) is Dictionary else {}
	)
	assert_eq(bool(own_doctrine.get("has_activated_ability", true)), false)
	assert_true(
		(own_doctrine.get("abilities", []) as Array).size() > 0,
		"own view includes structured passive Doctrine abilities",
	)
	assert_eq(
		(own_doctrine.get("effects", []) as Array).size(),
		0,
		"passive-only Doctrine has no flattened activated effects",
	)
	var other_doctrine: Dictionary = {}
	for raw_player in view.get("players", []):
		if raw_player is Dictionary and int((raw_player as Dictionary).get("seat", -1)) != 0:
			var raw_doctrine = (raw_player as Dictionary).get("doctrine", {})
			if raw_doctrine is Dictionary:
				other_doctrine = raw_doctrine
			break
	assert_true(
		str(other_doctrine.get("id", "")) == "mil_d_field_discipline",
		"opponent doctrine id stays visible",
	)
	assert_true((other_doctrine.get("abilities", []) as Array).size() > 0, "Doctrine abilities are public")
	assert_false(other_doctrine.has("effects"), "opponent doctrine activated internals are not projected")
	# When a Doctrine does have an activated ability, its flattened effects are
	# projected only to the owning seat for AI scoring.
	var active_config := {
		"id": "synthetic_active",
		"name": "Synthetic Active",
		"faction": "industry",
		"effects": [{"op": "gain_life", "amount": 1}],
		"abilities":
		[
			{"kind": "triggered", "name": "Passive", "trigger": "turn_started", "effects": []},
			{
				"kind": "activated",
				"name": "Active",
				"timing": "development",
				"once_per_turn": true,
				"effects": [{"op": "gain_life", "amount": 1}],
			},
		],
		"has_activated_ability": true,
	}
	engine.state.get_player(0)["doctrine"] = {"id": "synthetic_active", "config": active_config}
	var activated_view: Dictionary = engine.get_player_view(0)
	var activated_own: Dictionary = activated_view["you"]["doctrine"] as Dictionary
	assert_eq(bool(activated_own.get("has_activated_ability", false)), true)
	assert_true((activated_own.get("effects", []) as Array).size() > 0, "owner sees activated effects")
	var activated_other: Dictionary = activated_view["players"][1]["doctrine"] as Dictionary
	assert_false(activated_other.has("effects"), "opponent still does not see activated effects")
