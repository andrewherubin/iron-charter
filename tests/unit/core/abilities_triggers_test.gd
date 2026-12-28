extends "res://tests/framework/test_case.gd"
## Tests for M3 engine extensions: doctrine persistent effects, static/triggered/activated
## abilities, global targets, operation removal, multi-defender blocking, toughness<=0.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _filler_deck(faction: String, count: int = 8) -> Array:
	var cards: Array = []
	for i in range(count):
		cards.append({"card_id": "f_%s_%d" % [faction, i], "name": "Filler", "kind": "unit", "factions": [faction]})
	return cards


func _unit(card_id: String, faction: String, power: int, toughness: int, abilities: Array = []) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": abilities,
	}


func _static_ability(scope: String, power: int, toughness: int, restrictions: Array = []) -> Dictionary:
	return {
		"kind": "static",
		"name": "Aura",
		"trigger": "",
		"effects":
		[
			{
				"op": "modify_stats",
				"target": {"scope": scope, "restrictions": restrictions},
				"power": power,
				"toughness": toughness,
				"duration": "while_source_on_battlefield",
			}
		],
	}


func _triggered_ability(trigger: String, effects: Array) -> Dictionary:
	return {"kind": "triggered", "name": "Trig", "trigger": trigger, "effects": effects}


func _activated_ability(
	effects: Array, cost: Dictionary = {"generic": 0, "pips": {}}, timing: String = "development", once: bool = true
) -> Dictionary:
	return {
		"kind": "activated",
		"name": "Act",
		"cost": cost,
		"effects": effects,
		"once_per_turn": once,
		"timing": timing,
	}


func _two_player_config(
	p1_cards: Array, p2_cards: Array, extra1: Dictionary = {}, extra2: Dictionary = {}
) -> Dictionary:
	var p1 := {"name": "P1", "primary_faction": "industry", "deck_config": p1_cards}
	var p2 := {"name": "P2", "primary_faction": "military", "deck_config": p2_cards}
	for k in extra1.keys():
		p1[k] = extra1[k]
	for k in extra2.keys():
		p2[k] = extra2[k]
	return {"match_id": "abil", "seed": 1, "players": [p1, p2]}


func _start(engine) -> void:
	var res = engine.submit_action(
		{"action_id": 1, "actor": engine.state.active_seat, "type": "start_match", "payload": {}}
	)
	assert_true(res.get("ok", false), "start should succeed: %s" % str(res))


func _to_dev(engine) -> void:
	_start(engine)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": engine.state.active_seat,
					"type": "end_phase",
					"payload": {}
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
					"actor": engine.state.active_seat,
					"type": "end_phase",
					"payload": {}
				}
			)
			. get("ok", false)
		)
	)


func test_doctrine_persistent_effects_apply_at_match_start() -> void:
	var p1_cards := _filler_deck("industry", 8)
	var p2_cards := _filler_deck("military", 8)
	var doctrine := {
		"id": "doc_persist",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"persistent_effects":
		[
			{"op": "gain_resource_capacity", "faction": "industry", "amount": 1},
			{"op": "gain_life", "amount": 2},
		],
	}
	var engine = GameEngineScript.create_match(
		_two_player_config(p1_cards, p2_cards, {"doctrine_id": "doc_persist", "doctrine_config": doctrine})
	)
	var p1 = engine.state.get_player(0)
	assert_eq(int(p1["life"]), 32, "persistent gain_life should apply at setup")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2, "persistent capacity should apply at setup")
	assert_eq(int(p1["resources"]["industry"]["available"]), 2)
	var p2 = engine.state.get_player(1)
	assert_eq(int(p2["life"]), 30, "other player unaffected")
	assert_eq(int(p2["resources"]["industry"]["capacity"]), 0)
	# Activated ability from doctrine config still works.
	_to_dev(engine)
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_true(r.get("ok", false), "doctrine activate should work: %s" % str(r))
	assert_eq(int(engine.state.get_player(0)["life"]), 33)


func test_static_ability_modifies_stats_and_ends_when_source_leaves() -> void:
	var lord := _unit("lord", "industry", 2, 2, [_static_ability("friendly_unit", 1, 1, ["other"])])
	var other := _unit("other", "industry", 1, 1)
	var config := _two_player_config([lord, other] + _filler_deck("industry", 6), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p1 = engine.state.get_player(0)
	# Find hidden hand cards; deploy by direct card instance access through actions is not guaranteed;
	# inspect hand to find lord/other.
	var lord_id := -1
	var other_id := -1
	for raw in p1["zones"]["hand"]:
		var c: Dictionary = engine.state.card_instances[str(int(raw))]
		if str(c.get("card_id", "")) == "lord":
			lord_id = int(raw)
		if str(c.get("card_id", "")) == "other":
			other_id = int(raw)
	assert_true(lord_id != -1 and other_id != -1, "both units should be in opening hand")
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": lord_id, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	assert_eq(int(engine.state.card_instances[str(lord_id)]["power"]), 2, "source of 'other' aura does not buff itself")
	assert_eq(int(engine.state.card_instances[str(lord_id)]["toughness"]), 2)
	# Summoning sick prevents attacking but deploying 'other' still possible.
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": other_id, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	assert_eq(int(engine.state.card_instances[str(other_id)]["power"]), 2, "other friendly unit gets +1 power")
	assert_eq(int(engine.state.card_instances[str(other_id)]["toughness"]), 2, "other friendly unit gets +1 toughness")
	# Remove lord from battlefield via direct engine helper to simulate destruction; aura ends.
	var events: Array = []
	engine._destroy_nonleader(engine.state.get_player(0), lord_id, events, "test")
	engine._run_checkpoint(events)
	assert_eq(int(engine.state.card_instances[str(other_id)]["power"]), 1, "aura ends when source leaves")
	assert_eq(int(engine.state.card_instances[str(other_id)]["toughness"]), 1)


func test_modify_stats_temporary_and_permanent_durations() -> void:
	var config := _two_player_config(_filler_deck("industry", 8), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p2 = engine.state.get_player(1)
	# Put a target unit on P2's battlefield directly.
	p2["zones"]["battlefield"] = [901]
	engine.state.card_instances["901"] = {
		"instance_id": 901,
		"card_id": "test_unit",
		"name": "Target",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 3,
		"base_power": 1,
		"base_toughness": 3,
		"abilities": [],
		"abilities_used": {},
		"owner_seat": 1,
		"controller_seat": 1,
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
	# Apply a temporary -1/-1 until end of turn to the opposing unit.
	var events: Array = []
	var effect := {
		"op": "modify_stats",
		"target": {"scope": "opposing_unit"},
		"power": -1,
		"toughness": -1,
		"duration": "until_end_of_turn"
	}
	var res := EffectExecutor.apply_effects(engine, 0, [effect], {}, events, [{"instance_id": 901}], {})
	assert_true(res.get("ok", false), "modify_stats should apply: %s" % str(res))
	assert_eq(int(engine.state.card_instances["901"]["power"]), 0)
	assert_eq(int(engine.state.card_instances["901"]["toughness"]), 2)
	# Advance through Combat and Post-Combat Development to END: temporary clears only at End.
	for _i in range(2):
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
		int(engine.state.card_instances["901"]["power"]), 0, "temporary power persists into Post-Combat Development"
	)
	assert_eq(int(engine.state.card_instances["901"]["toughness"]), 2)
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(int(engine.state.card_instances["901"]["power"]), 1, "temporary power cleared at End")
	assert_eq(int(engine.state.card_instances["901"]["toughness"]), 3, "temporary toughness cleared at End")
	# Permanent modification changes base stats.
	var perm := {
		"op": "modify_stats", "target": {"scope": "any_unit"}, "power": 2, "toughness": 0, "duration": "permanent"
	}
	var res2 := EffectExecutor.apply_effects(engine, 0, [perm], {}, [], [{"instance_id": 901}], {})
	assert_true(res2.get("ok", false))
	assert_eq(int(engine.state.card_instances["901"]["power"]), 3, "permanent power applied")
	assert_eq(int(engine.state.card_instances["901"]["base_power"]), 3)


func test_zero_toughness_unit_is_destroyed_at_checkpoint() -> void:
	var config := _two_player_config(_filler_deck("industry", 8), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [902]
	engine.state.card_instances["902"] = {
		"instance_id": 902,
		"card_id": "fragile",
		"name": "Fragile",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"base_power": 1,
		"base_toughness": 1,
		"abilities": [],
		"abilities_used": {},
		"owner_seat": 1,
		"controller_seat": 1,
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
	var events: Array = []
	var effect := {
		"op": "modify_stats", "target": {"scope": "any_unit"}, "power": 0, "toughness": -1, "duration": "permanent"
	}
	var res := EffectExecutor.apply_effects(engine, 0, [effect], {}, events, [{"instance_id": 902}], {})
	assert_true(res.get("ok", false), "modify should apply: %s" % str(res))
	var p2_after = engine.state.get_player(1)
	assert_false(p2_after["zones"]["battlefield"].has(902), "toughness 0 unit destroyed at checkpoint")
	assert_true(p2_after["zones"]["graveyard"].has(902), "destroyed unit goes to discard")


func test_triggered_ability_turn_started_auto_resolves() -> void:
	var trigger_unit := _unit(
		"start_gain", "industry", 1, 2, [_triggered_ability("turn_started", [{"op": "gain_life", "amount": 1}])]
	)
	var config := _two_player_config([trigger_unit] + _filler_deck("industry", 7), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p1 = engine.state.get_player(0)
	var tid := -1
	for raw in p1["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "start_gain":
			tid = int(raw)
	assert_true(tid != -1, "trigger unit in opening hand")
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": tid, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	# Pass P1's turn and P2's turn: P1's next Start should trigger +1 life.
	for _i in range(4):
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
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.get_player(0)["life"]), 31, "turn_started trigger should gain 1 life")


func test_triggered_ability_unit_destroyed_draws_card() -> void:
	var watcher := _unit(
		"watcher", "industry", 1, 2, [_triggered_ability("unit_destroyed", [{"op": "draw_cards", "count": 1}])]
	)
	var victim := _unit("victim", "industry", 1, 1)
	var config := _two_player_config([watcher, victim] + _filler_deck("industry", 6), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p1 = engine.state.get_player(0)
	var wid := -1
	var vid := -1
	for raw in p1["zones"]["hand"]:
		var cid := str(engine.state.card_instances[str(int(raw))].get("card_id", ""))
		if cid == "watcher":
			wid = int(raw)
		if cid == "victim":
			vid = int(raw)
	assert_true(wid != -1 and vid != -1)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": wid, "payment": {}}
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
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": vid, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	var hand_before = engine.state.get_player(0)["zones"]["hand"].size()
	var deck_before = engine.state.get_player(0)["zones"]["deck"].size()
	# Destroy victim via checkpoint helper.
	var events: Array = []
	var victim_card: Dictionary = engine.state.card_instances[str(vid)]
	victim_card["damage"] = 5
	engine._run_checkpoint(events)
	assert_false(engine.state.get_player(0)["zones"]["battlefield"].has(vid))
	assert_true(engine.state.get_player(0)["zones"]["graveyard"].has(vid))
	assert_eq(engine.state.get_player(0)["zones"]["hand"].size(), hand_before + 1, "unit_destroyed trigger drew a card")
	assert_eq(engine.state.get_player(0)["zones"]["deck"].size(), deck_before - 1)
	var found_resolved := false
	for ev in events:
		if str(ev.get("type", "")) == "ability_trigger_resolved":
			found_resolved = true
	assert_true(found_resolved, "triggered ability should emit resolution event")


func test_triggered_ability_attacked_requires_target_and_resumes_combat() -> void:
	var guard := _unit(
		"guard",
		"military",
		1,
		2,
		[
			_triggered_ability(
				"attacked", [{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}}]
			)
		]
	)
	var config := _two_player_config([_filler_deck("industry", 8)], [guard] + _filler_deck("military", 7))
	var engine = GameEngineScript.create_match(config)
	# Deploy guard for P2? Deploy only active player's hand; easier place directly on P2 battlefield for this rules test.
	var p1 = engine.state.get_player(0)
	_start(engine)
	p1["zones"]["battlefield"] = [950]
	engine.state.card_instances["950"] = {
		"instance_id": 950,
		"card_id": "att",
		"name": "Att",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"base_power": 2,
		"base_toughness": 2,
		"abilities": [],
		"abilities_used": {},
		"owner_seat": 0,
		"controller_seat": 0,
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
	var p2 = engine.state.get_player(1)
	var guard_id := -1
	for raw in p2["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "guard":
			guard_id = int(raw)
	assert_true(guard_id != -1)
	# Move guard into play manually for a deterministic attacker-window test.
	p2["zones"]["hand"].erase(guard_id)
	p2["zones"]["battlefield"].append(guard_id)
	engine.state.card_instances[str(guard_id)]["zone"] = "battlefield"
	engine.state.card_instances[str(guard_id)]["ready"] = true
	engine.state.card_instances[str(guard_id)]["summoning_sick"] = false
	# Advance P1 to COMBAT.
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
	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 950, "target_seat": 1}]},
			}
		)
	)
	assert_true(atk.get("ok", false), "attack should succeed: %s" % str(atk))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "ability_trigger", "defender trigger requires target")
	assert_eq(int(engine.state.pending_decision.get("seat", -1)), 1)
	assert_true(
		engine.state.deferred_combat.is_empty() == false, "combat blocks window deferred while trigger resolves"
	)
	assert_true(engine.state.pending_decision.is_empty() == false)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var resolve_actions: Array = []
	for a in legal:
		if str(a.get("type", "")) == "resolve_trigger":
			resolve_actions.append(a)
	assert_eq(resolve_actions.size(), 1, "one legal target option for defender trigger")
	# Active player cannot resolve defender's decision.
	var wrong_actor = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "resolve_trigger",
				"payload": {"targets": [{"seat": 0}]},
			}
		)
	)
	assert_false(wrong_actor.get("ok", true))
	# Defender resolves targeting P1.
	var res = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "resolve_trigger",
				"payload": {"targets": [{"seat": 0}]},
			}
		)
	)
	assert_true(res.get("ok", false), "defender should resolve trigger: %s" % str(res))
	assert_eq(int(engine.state.get_player(0)["life"]), 28, "trigger dealt 2 damage to attacker player")
	assert_eq(str(engine.state.pending_decision.get("type", "")), "combat", "deferred blocks window opened")
	assert_eq(str(engine.state.pending_decision.get("step", "")), "blocks")


func test_active_attacker_eliminated_by_attacked_trigger_clears_combat_and_advances_turn() -> void:
	# Regression: a 3-player FFA attacker killed by an attacked trigger must not
	# leave a stale combat decision into the next player's turn.
	var atk_config := _filler_deck("industry", 8)
	var def_config := _filler_deck("military", 8)
	var third_config := _filler_deck("commerce", 8)
	var config := {
		"match_id": "elim_mid_attack",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": atk_config},
			{"name": "P2", "primary_faction": "military", "deck_config": def_config},
			{"name": "P3", "primary_faction": "commerce", "deck_config": third_config},
		],
	}
	var engine = GameEngineScript.create_match(config)
	_start(engine)
	var p1 = engine.state.get_player(0)
	p1["life"] = 1
	p1["zones"]["battlefield"] = [950]
	engine.state.card_instances["950"] = {
		"instance_id": 950,
		"card_id": "att",
		"name": "Att",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"base_power": 2,
		"base_toughness": 2,
		"abilities": [],
		"abilities_used": {},
		"owner_seat": 0,
		"controller_seat": 0,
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
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [951]
	engine.state.card_instances["951"] = {
		"instance_id": 951,
		"card_id": "safehouse",
		"name": "Safehouse",
		"kind": "infrastructure",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 0,
		"toughness": 0,
		"base_power": 0,
		"base_toughness": 0,
		"abilities":
		[
			_triggered_ability(
				"attacked",
				[
					{
						"op": "deal_damage_to_player",
						"each": true,
						"target": {"scope": "any_opponent"},
						"amount": 1,
					}
				]
			)
		],
		"abilities_used": {},
		"owner_seat": 1,
		"controller_seat": 1,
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
	var res: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 950, "target_seat": 1}]},
			}
		)
	)
	assert_true(res.get("ok", false), "attack should resolve: %s" % str(res))
	assert_false(engine.state.is_player_alive(0), "attacker should be eliminated by the attacked trigger")
	assert_false(engine.state.game_over, "3-player game continues after one elimination")
	assert_eq(int(engine.state.active_seat), 1, "turn advances to next living seat")
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_true(engine.state.pending_decision.is_empty(), "stale combat decision must be cleared")
	assert_eq(int(engine.state.step), GameStateScript.Step.NONE)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var actor_types: Array = []
	for raw_action in legal:
		if raw_action is Dictionary and int((raw_action as Dictionary).get("actor", -1)) == 1:
			actor_types.append(str((raw_action as Dictionary).get("type", "")))
	assert_true(actor_types.has("end_phase"), "new active player should get start-phase actions")
	assert_false(actor_types.has("skip_blocks") or actor_types.has("resolve_combat"))


func test_attacker_and_defender_triggers_resolve_in_apnap_order() -> void:
	var attacker := _unit(
		"atk_trig", "industry", 2, 2, [_triggered_ability("attack_declared", [{"op": "gain_life", "amount": 1}])]
	)
	var defender := _unit(
		"def_trig", "military", 1, 2, [_triggered_ability("attacked", [{"op": "gain_life", "amount": 1}])]
	)
	var config := _two_player_config([attacker] + _filler_deck("industry", 7), [defender] + _filler_deck("military", 7))
	var engine = GameEngineScript.create_match(config)
	_start(engine)
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	# Move attacker to P1 battlefield and defender to P2 battlefield manually.
	var att_id := -1
	for raw in p1["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "atk_trig":
			att_id = int(raw)
	var def_id := -1
	for raw in p2["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "def_trig":
			def_id = int(raw)
	assert_true(att_id != -1 and def_id != -1)
	p1["zones"]["hand"].erase(att_id)
	p1["zones"]["battlefield"].append(att_id)
	engine.state.card_instances[str(att_id)]["zone"] = "battlefield"
	engine.state.card_instances[str(att_id)]["ready"] = true
	engine.state.card_instances[str(att_id)]["summoning_sick"] = false
	p2["zones"]["hand"].erase(def_id)
	p2["zones"]["battlefield"].append(def_id)
	engine.state.card_instances[str(def_id)]["zone"] = "battlefield"
	engine.state.card_instances[str(def_id)]["ready"] = true
	engine.state.card_instances[str(def_id)]["summoning_sick"] = false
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
	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": att_id, "target_seat": 1}]},
			}
		)
	)
	assert_true(atk.get("ok", false), "attack should succeed: %s" % str(atk))
	assert_eq(int(p1["life"]), 31, "attacker trigger resolved")
	assert_eq(int(p2["life"]), 31, "defender trigger resolved")
	var resolved_order: Array = []
	for ev in atk.get("events", []):
		if str(ev.get("type", "")) == "ability_trigger_resolved":
			resolved_order.append(int(ev.get("actor", -1)))
	assert_eq(str(resolved_order), "[0, 1]", "events should resolve active attacker first, then defender")


func test_activated_ability_development_once_per_turn_and_reset() -> void:
	var ability_unit := _unit(
		"ability_unit",
		"industry",
		1,
		2,
		[
			_activated_ability(
				[{"op": "gain_life", "amount": 2}], {"generic": 0, "pips": {"industry": 1}}, "development", true
			)
		]
	)
	var config := _two_player_config([ability_unit] + _filler_deck("industry", 7), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p1 = engine.state.get_player(0)
	var uid := -1
	for raw in p1["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "ability_unit":
			uid = int(raw)
	assert_true(uid != -1)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": uid, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var has_activate := false
	for a in legal:
		if str(a.get("type", "")) == "activate_ability" and int(a.get("actor", -1)) == 0:
			has_activate = true
	assert_true(has_activate, "legal actions should include activated ability")
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": uid, "ability_index": 0, "payment": {"industry": 1}},
			}
		)
	)
	assert_true(r.get("ok", false), "ability should activate: %s" % str(r))
	assert_eq(int(p1["life"]), 32)
	assert_eq(int(p1["resources"]["industry"]["available"]), 0)
	var again = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": uid, "ability_index": 0, "payment": {"industry": 1}},
			}
		)
	)
	assert_false(again.get("ok", true), "second activation same turn must be rejected")
	assert_eq(str(again.get("error", "")), "ABILITY_ALREADY_USED")
	# Pass turns and come back to P1 turn 2: ability usable again.
	for _i in range(4):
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
	assert_eq(int(engine.state.active_seat), 0)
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
	var r2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": uid, "ability_index": 0, "payment": {"industry": 1}},
			}
		)
	)
	assert_true(r2.get("ok", false), "ability should reset next turn: %s" % str(r2))
	assert_eq(int(engine.state.get_player(0)["life"]), 34)


func test_activated_ability_timing_rejected_outside_window() -> void:
	var ability_unit := _unit(
		"combat_ability",
		"industry",
		2,
		2,
		[_activated_ability([{"op": "gain_life", "amount": 1}], {"generic": 0, "pips": {}}, "combat", false)]
	)
	var config := _two_player_config([ability_unit] + _filler_deck("industry", 7), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p1 = engine.state.get_player(0)
	var uid := -1
	for raw in p1["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "combat_ability":
			uid = int(raw)
	assert_true(uid != -1)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": uid, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	var wrong_phase = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": uid, "ability_index": 0, "payment": {}},
			}
		)
	)
	assert_false(wrong_phase.get("ok", true))
	assert_eq(str(wrong_phase.get("error", "")), "WRONG_PHASE")
	# Advance to COMBAT: combat-timed ability works.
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
	var ok = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": uid, "ability_index": 0, "payment": {}},
			}
		)
	)
	assert_true(ok.get("ok", false), "combat-timed ability should work in COMBAT: %s" % str(ok))
	assert_eq(int(engine.state.get_player(0)["life"]), 31)
