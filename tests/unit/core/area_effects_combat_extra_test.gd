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


func test_each_effect_hits_all_legal_targets() -> void:
	var config := _two_player_config(
		_filler_deck("industry", 8), _filler_deck("military", 8), {"secondary_faction": "commerce"}, {}
	)
	# Turn into 3-player FFA to test multiple opponents.
	config["players"].append({"name": "P3", "primary_faction": "commerce", "deck_config": _filler_deck("commerce", 8)})
	var engine = GameEngineScript.create_match(config)
	_start(engine)
	var p2 = engine.state.get_player(1)
	var p3 = engine.state.get_player(2)
	# Place one unit for each player.
	for setup in [[0, 900, "industry"], [1, 901, "military"], [2, 902, "commerce"]]:
		var seat := int(setup[0])
		var iid := int(setup[1])
		var faction := str(setup[2])
		engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
		engine.state.card_instances[str(iid)] = {
			"instance_id": iid,
			"card_id": "u%d" % iid,
			"name": "U",
			"kind": "unit",
			"factions": [faction],
			"cost": {"generic": 0, "pips": {}},
			"power": 1,
			"toughness": 3,
			"base_power": 1,
			"base_toughness": 3,
			"abilities": [],
			"abilities_used": {},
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
	var events: Array = []
	var player_each := {
		"op": "deal_damage_to_player",
		"amount": 1,
		"each": true,
		"target": {"scope": "any_opponent"},
	}
	var res := EffectExecutor.apply_effects(engine, 0, [player_each], {}, events, [], {})
	assert_true(res.get("ok", false), "each player damage should apply: %s" % str(res))
	assert_eq(int(engine.state.get_player(0)["life"]), 30, "controller not damaged by any_opponent")
	assert_eq(int(p2["life"]), 29, "opponent 2 damaged")
	assert_eq(int(p3["life"]), 29, "opponent 3 damaged")
	var unit_each := {
		"op": "deal_damage",
		"amount": 1,
		"each": true,
		"target": {"scope": "opposing_unit"},
	}
	var res2 := EffectExecutor.apply_effects(engine, 0, [unit_each], {}, events, [], {})
	assert_true(res2.get("ok", false), "each unit damage should apply: %s" % str(res2))
	assert_eq(int(engine.state.card_instances["900"]["damage"]), 0, "own unit unaffected")
	assert_eq(int(engine.state.card_instances["901"]["damage"]), 1, "opponent unit 2 damaged")
	assert_eq(int(engine.state.card_instances["902"]["damage"]), 1, "opponent unit 3 damaged")


func test_operation_can_be_destroyed_without_resolving() -> void:
	var config := _two_player_config(
		_filler_deck("industry", 8),
		_filler_deck("military", 8),
		{},
		{
			"deck_config":
			(
				[
					{
						"card_id": "op_trap",
						"name": "Trap",
						"kind": "operation",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}},
						"trigger": "turn_started",
						"effects": [{"op": "gain_life", "amount": 5}],
					}
				]
				+ _filler_deck("military", 7)
			)
		}
	)
	var engine = GameEngineScript.create_match(config)
	_start(engine)
	var p2 = engine.state.get_player(1)
	var op_id := -1
	for raw in p2["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw))].get("card_id", "")) == "op_trap":
			op_id = int(raw)
	assert_true(op_id != -1)
	# Move set operation into P2 operation zone manually and preserve face-down.
	p2["zones"]["hand"].erase(op_id)
	p2["zones"]["operation_zone"].append(op_id)
	var op_card: Dictionary = engine.state.card_instances[str(op_id)]
	op_card["zone"] = "operation_zone"
	op_card["face_up"] = false
	assert_eq(str(op_card.get("zone", "")), "operation_zone")
	# P1 destroys the opponent's set Operation with a directive-like effect.
	var events: Array = []
	# Direct effect execution for deterministic checkpoint.
	var destroy_effect := {
		"op": "destroy_permanent",
		"target": {"scope": "opponent_operation"},
	}
	# P1 is active; validation should accept the hidden Operation target by object id.
	var res := EffectExecutor.apply_effects(engine, 0, [destroy_effect], {}, events, [{"instance_id": op_id}], {})
	assert_true(res.get("ok", false), "destroy opponent operation should work: %s" % str(res))
	assert_false(p2["zones"]["operation_zone"].has(op_id), "destroyed Operation leaves Operation Zone")
	assert_true(p2["zones"]["discard_pile"].has(op_id), "destroyed Operation goes to discard")
	assert_true(bool(op_card.get("face_up", false)), "discarded Operation identity is public in discard")
	assert_eq(int(p2["life"]), 30, "destroyed Operation must not resolve its effect")


func test_multiple_defenders_choose_blockers_in_turn_order() -> void:
	var config := _two_player_config(_filler_deck("industry", 8), _filler_deck("military", 8))
	config["players"].append({"name": "P3", "primary_faction": "commerce", "deck_config": _filler_deck("commerce", 8)})
	var engine = GameEngineScript.create_match(config)
	_start(engine)
	var p1 = engine.state.get_player(0)
	var p2 = engine.state.get_player(1)
	var p3 = engine.state.get_player(2)
	# P1 attacker on battlefield; P2 and P3 each have a blocker.
	p1["zones"]["battlefield"] = [910]
	engine.state.card_instances["910"] = _manual_unit(910, 0, "industry", 2, 2)
	p2["zones"]["battlefield"] = [911]
	engine.state.card_instances["911"] = _manual_unit(911, 1, "military", 1, 2)
	p3["zones"]["battlefield"] = [912]
	engine.state.card_instances["912"] = _manual_unit(912, 2, "commerce", 1, 2)
	# Move to COMBAT and attack both opponents with the same attacker? One attacker can target one opponent only.
	# Use two attackers: 910 -> P2, 913 -> P3.
	p1["zones"]["battlefield"].append(913)
	engine.state.card_instances["913"] = _manual_unit(913, 0, "industry", 2, 2)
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
				"payload":
				{
					"attackers":
					[
						{"instance_id": 910, "target_seat": 1},
						{"instance_id": 913, "target_seat": 2},
					]
				},
			}
		)
	)
	assert_true(atk.get("ok", false), "multi-defender attack should succeed: %s" % str(atk))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "combat")
	assert_eq(
		str(engine.state.pending_decision.get("pending_defenders", [])), "[1, 2]", "defenders queue in turn order"
	)
	# P2 assigns blocker 911 to attacker 910.
	var b1 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 911, "attacker_instance_id": 910}]},
			}
		)
	)
	assert_true(b1.get("ok", false), "P2 should assign blockers: %s" % str(b1))
	assert_eq(str(engine.state.pending_decision.get("step", "")), "blocks", "P3 still needs to decide")
	assert_eq(str(engine.state.pending_decision.get("pending_defenders", [])), "[2]")
	# P3 skips blocking.
	var skip = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 2, "type": "skip_blocks", "payload": {}}
	)
	assert_true(skip.get("ok", false), "P3 should skip blocks: %s" % str(skip))
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve")
	# Resolve: 911 blocks 910 (911 dies, 910 survives with 1 dmg); 913 unblocked deals 2 to P3.
	var res = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "resolve_combat", "payload": {}}
	)
	assert_true(res.get("ok", false), "resolve should work: %s" % str(res))
	assert_true(engine.state.get_player(1)["zones"]["discard_pile"].has(911), "P2 blocker destroyed")
	assert_eq(int(engine.state.get_player(2)["life"]), 28, "P3 took unblocked damage")


func _manual_unit(iid: int, seat: int, faction: String, power: int, toughness: int) -> Dictionary:
	return {
		"instance_id": iid,
		"card_id": "m%d" % iid,
		"name": "M%d" % iid,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"base_power": power,
		"base_toughness": toughness,
		"abilities": [],
		"abilities_used": {},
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


func test_static_toughness_aura_removal_can_be_lethal_at_checkpoint() -> void:
	var lord := _unit("aura_lord", "industry", 2, 2, [_static_ability("friendly_unit", 0, 1, ["other"])])
	var ally := _unit("aura_ally", "industry", 1, 2)
	var config := _two_player_config([lord, ally] + _filler_deck("industry", 6), _filler_deck("military", 8))
	var engine = GameEngineScript.create_match(config)
	_to_dev(engine)
	var p1 = engine.state.get_player(0)
	var lord_id := -1
	var ally_id := -1
	for raw in p1["zones"]["hand"]:
		var cid := str(engine.state.card_instances[str(int(raw))].get("card_id", ""))
		if cid == "aura_lord":
			lord_id = int(raw)
		if cid == "aura_ally":
			ally_id = int(raw)
	assert_true(lord_id != -1 and ally_id != -1)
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
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": ally_id, "payment": {}}
				}
			)
			. get("ok", false)
		)
	)
	# Ally has 2 toughness base + 1 aura = 3. Mark 2 damage (survives while aura active).
	engine.state.card_instances[str(ally_id)]["damage"] = 2
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(ally_id)]["toughness"]), 3)
	# Destroy the aura source and run checkpoint: ally toughness drops to 2 with 2 damage, dies.
	var events: Array = []
	engine._destroy_nonleader(engine.state.get_player(0), lord_id, events, "test")
	engine._run_checkpoint(events)
	var p1_after = engine.state.get_player(0)
	assert_true(p1_after["zones"]["discard_pile"].has(lord_id), "aura source destroyed")
	assert_true(p1_after["zones"]["discard_pile"].has(ally_id), "ally becomes lethal when aura ends")
