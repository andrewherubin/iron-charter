extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "fx2",
		"seed": 5,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "dir_dmg",
						"name": "Zap",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects": [{"op": "deal_damage_to_player", "amount": 3, "target": {"scope": "any_opponent"}}],
					},
					{
						"card_id": "u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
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
		],
	}


func _start_to_dev() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	return e


func test_directive_deals_damage_to_opponent() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_dmg":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1)
	var r = engine.submit_action(
		{
			"action_id": 4,
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"seat": 1}]}
		}
	)
	assert_true(r.get("ok", false), "should succeed: %s" % str(r))
	assert_eq(int(engine.state.get_player(1)["life"]), 27)
	assert_true(engine.state.get_player(0)["zones"]["discard_pile"].has(dir_id))


func test_directive_invalid_target_rejected_no_mutation() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_dmg":
			dir_id = int(idv)
			break
	var hash_before = engine.state.state_hash()
	var r = engine.submit_action(
		{
			"action_id": 4,
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"seat": 0}]}
		}
	)
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before)


func test_destroy_permanent_effect() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_boom",
		"name": "Boom",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "destroy_permanent", "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	# Put a target on battlefield
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = {
		"instance_id": 900,
		"card_id": "t",
		"name": "T",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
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
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	var dir_id = -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_boom":
			dir_id = int(idv)
	var r = engine.submit_action(
		{
			"action_id": 4,
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": 900}]}
		}
	)
	assert_true(r.get("ok", false), "destroy should succeed: %s" % str(r))
	assert_false(engine.state.get_player(1)["zones"]["battlefield"].has(900))
	assert_true(engine.state.get_player(1)["zones"]["discard_pile"].has(900))


func _opponent_unit(instance_id: int, toughness: int) -> Dictionary:
	return {
		"instance_id": instance_id,
		"card_id": "t",
		"name": "T",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": toughness,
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


func test_player_damage_does_not_damage_units() -> void:
	# Rule 10.3: damage to a player reduces only that player's life, not units.
	var engine = _start_to_dev()
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = _opponent_unit(900, 3)
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_dmg":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1)
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"seat": 1}]},
			}
		)
	)
	assert_true(r.get("ok", false), "directive should succeed: %s" % str(r))
	assert_eq(int(engine.state.get_player(1)["life"]), 27, "player should take 3 damage")
	var unit: Dictionary = engine.state.card_instances["900"]
	assert_eq(int(unit.get("damage", -1)), 0, "player damage must not mark unit damage")
	assert_true(engine.state.get_player(1)["zones"]["battlefield"].has(900), "unit should remain on battlefield")


func test_unit_damage_marks_damage_and_not_player_life() -> void:
	# Rule 10.3: damage to a unit marks damage on it and does not reduce player life.
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_unit_dmg",
		"name": "Burn",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "deal_damage", "amount": 1, "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = _opponent_unit(900, 3)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dir_id = -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_unit_dmg":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1, "directive should be in opening hand")
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": 900}]},
			}
		)
	)
	assert_true(r.get("ok", false), "directive should succeed: %s" % str(r))
	assert_eq(int(engine.state.card_instances["900"].get("damage", -1)), 1, "unit should have 1 damage marked")
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "unit damage must not reduce player life")


func _team_config_with_directive(effects: Array) -> Dictionary:
	var players: Array = [
		{"name": "A1", "primary_faction": "industry", "team": "red"},
		{"name": "B1", "primary_faction": "military", "team": "blue"},
		{"name": "A2", "primary_faction": "commerce", "team": "red"},
		{"name": "B2", "primary_faction": "government", "team": "blue"},
	]
	for i in range(players.size()):
		var deck: Array = []
		for j in range(8):
			(
				deck
				. append(
					{
						"card_id": "dir_t%d_%d" % [i, j],
						"name": "DirT",
						"kind": "directive",
						"factions": [str(players[i]["primary_faction"])],
						"cost": {"generic": 0, "pips": {}},
						"effects": effects,
					}
				)
			)
		players[i]["deck_config"] = deck
	return {"match_id": "team_scope", "seed": 3, "players": players}


func _start_team_to_dev(config: Dictionary) -> GameEngineScript:
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)
	return engine


func _team_unit(instance_id: int, seat: int, faction: String, toughness: int) -> Dictionary:
	return {
		"instance_id": instance_id,
		"card_id": "unit_%d" % instance_id,
		"name": "Unit",
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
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
	}


func test_any_player_scope_allows_self_teammate_and_opponent() -> void:
	# Rule 10.2: any_player scope permits self, teammate, and opponent targets.
	var config = _team_config_with_directive(
		[{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_player"}}]
	)
	var engine = _start_team_to_dev(config)
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	assert_true(hand.size() >= 4, "should have directives in hand")
	# Target self (seat 0), teammate (seat 2), opponent (seat 1).
	var targets := [0, 2, 1]
	for i in range(targets.size()):
		var seat := int(targets[i])
		var iid := int(hand[i])
		var life_before = int(engine.state.get_player(seat)["life"])
		var r = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "play_directive",
					"payload": {"instance_id": iid, "payment": {}, "targets": [{"seat": seat}]},
				}
			)
		)
		assert_true(r.get("ok", false), "any_player target seat %d should succeed: %s" % [seat, str(r)])
		assert_eq(int(engine.state.get_player(seat)["life"]), life_before - 2)


func test_any_opponent_scope_excludes_teammate() -> void:
	# Rule 10.2: any_opponent scope must reject teammates.
	var config = _team_config_with_directive(
		[{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}}]
	)
	var engine = _start_team_to_dev(config)
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	var hash_before = engine.state.state_hash()
	var teammate_play = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": int(hand[0]), "payment": {}, "targets": [{"seat": 2}]},
			}
		)
	)
	assert_false(teammate_play.get("ok", true), "teammate target must be rejected: %s" % str(teammate_play))
	assert_eq(str(teammate_play.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before, "rejected teammate target must not mutate state")
	# Opponent target succeeds.
	var opp_play = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": int(hand[0]), "payment": {}, "targets": [{"seat": 1}]},
			}
		)
	)
	assert_true(opp_play.get("ok", false), "opponent target should succeed: %s" % str(opp_play))
	assert_eq(int(engine.state.get_player(1)["life"]), 28)


func test_opposing_unit_scope_excludes_teammate_unit() -> void:
	# Rule 10.2: opposing_unit scope rejects teammate's units and accepts opposing units.
	var config = _team_config_with_directive([{"op": "deal_damage", "amount": 1, "target": {"scope": "opposing_unit"}}])
	var engine = _start_team_to_dev(config)
	var p2 = engine.state.get_player(1)
	var p3 = engine.state.get_player(2)
	p2["zones"]["battlefield"] = [952]
	p3["zones"]["battlefield"] = [953]
	engine.state.card_instances["952"] = _team_unit(952, 1, "military", 2)
	engine.state.card_instances["953"] = _team_unit(953, 2, "commerce", 2)
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	var hash_before = engine.state.state_hash()
	var teammate_unit_play = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": int(hand[0]), "payment": {}, "targets": [{"instance_id": 953}]},
			}
		)
	)
	assert_false(teammate_unit_play.get("ok", true), "teammate unit must be rejected: %s" % str(teammate_unit_play))
	assert_eq(str(teammate_unit_play.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before, "rejected teammate unit target must not mutate state")
	var opposing_play = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": int(hand[0]), "payment": {}, "targets": [{"instance_id": 952}]},
			}
		)
	)
	assert_true(opposing_play.get("ok", false), "opposing unit target should succeed: %s" % str(opposing_play))
	assert_eq(int(engine.state.card_instances["952"].get("damage", -1)), 1)
	assert_eq(int(engine.state.card_instances["953"].get("damage", -1)), 0)


func test_lethal_effect_damage_destroys_unit_to_discard() -> void:
	# Rule 5.5/10.3: lethal damage to a unit destroys it at the checkpoint.
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_burn3",
		"name": "Burn3",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "deal_damage", "amount": 3, "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = _opponent_unit(900, 2)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dir_id = -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_burn3":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1, "directive should be in opening hand")
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": 900}]},
			}
		)
	)
	assert_true(r.get("ok", false), "lethal damage directive should succeed: %s" % str(r))
	p2 = engine.state.get_player(1)
	assert_false(p2["zones"]["battlefield"].has(900), "lethally damaged unit must leave battlefield")
	assert_true(p2["zones"]["discard_pile"].has(900), "destroyed unit must go to discard")
	var card: Dictionary = engine.state.card_instances["900"]
	assert_eq(str(card.get("zone", "")), "discard_pile")
	assert_eq(int(card.get("damage", -1)), 0, "destroyed unit damage resets")
	assert_false(engine.state.game_over, "destroying a unit must not end the game")


func test_lethal_effect_damage_returns_deployed_leader_to_leader_zone_with_tax() -> void:
	# Rule 5.5/4.4/7.4: lethal damage to a deployed Leader returns it to the Leader
	# Zone with +2 generic tax; controller stays alive with unchanged life.
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_burn3",
		"name": "Burn3",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "deal_damage", "amount": 3, "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p2 = engine.state.get_player(1)
	var leader_id = int(p2["leader"]["instance_id"])
	p2["zones"]["leader_zone"].erase(leader_id)
	p2["zones"]["battlefield"].append(leader_id)
	var leader: Dictionary = engine.state.card_instances[str(leader_id)]
	leader["zone"] = "battlefield"
	leader["face_up"] = true
	leader["ready"] = true
	leader["power"] = 1
	leader["toughness"] = 2
	leader["base_power"] = 1
	leader["base_toughness"] = 2
	var life_before = int(p2["life"])
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dir_id = -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_burn3":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1, "directive should be in opening hand")
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": leader_id}]},
			}
		)
	)
	assert_true(r.get("ok", false), "lethal damage to Leader should succeed: %s" % str(r))
	p2 = engine.state.get_player(1)
	assert_false(p2["zones"]["battlefield"].has(leader_id), "Leader must leave battlefield")
	assert_true(p2["zones"]["leader_zone"].has(leader_id), "Leader must return to Leader Zone")
	assert_false(p2["zones"]["discard_pile"].has(leader_id), "Leader must not go to discard")
	assert_eq(int(p2["leader"]["tax_generic"]), 2, "Leader tax must increase by +2 generic")
	assert_eq(int(p2["life"]), life_before, "destroying Leader must not reduce controller life")
	assert_eq(int(p2["status"]), 0, "controller must stay ALIVE")  # ALIVE
	assert_false(engine.state.game_over, "Leader destruction must not end the game")


func test_cannot_target_cards_in_hidden_zones_by_identity() -> void:
	# Rule 11.3: hidden cards (hand, deck, face-down Operation) cannot be targeted
	# by identity unless an effect explicitly permits it.
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_boom3",
		"name": "Boom3",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "destroy_permanent", "target": {"scope": "any_unit"}}],
	}
	# Give P2 extra deck cards so a card remains in the deck after the opening hand.
	config["players"][1]["deck_config"].append(
		{"card_id": "m6", "name": "M6", "kind": "unit", "factions": ["military"]}
	)
	config["players"][1]["deck_config"].append(
		{"card_id": "m7", "name": "M7", "kind": "unit", "factions": ["military"]}
	)
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p2 = engine.state.get_player(1)
	assert_true(p2["zones"]["hand"].size() >= 3, "P2 should have hand cards")
	# Pick one hand card, one deck card, and move one hand card face-down to the Operation Zone.
	var hand_card_id = int(p2["zones"]["hand"][0])
	var deck_card_id = int(p2["zones"]["deck"][0])
	var op_card_id = int(p2["zones"]["hand"][1])
	p2["zones"]["hand"].erase(op_card_id)
	p2["zones"]["operation_zone"].append(op_card_id)
	engine.state.card_instances[str(op_card_id)]["zone"] = "operation_zone"
	engine.state.card_instances[str(op_card_id)]["face_up"] = false
	# Find the directive in P1's hand.
	var dir_id := -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c: Dictionary = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_boom3":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1, "directive should be in opening hand")
	var hidden_targets := [hand_card_id, deck_card_id, op_card_id]
	var hash_before = engine.state.state_hash()
	for hidden_id in hidden_targets:
		var r = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "play_directive",
					"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": hidden_id}]},
				}
			)
		)
		assert_false(r.get("ok", true), "hidden card %d must not be targetable: %s" % [hidden_id, str(r)])
		assert_eq(str(r.get("error", "")), "INVALID_TARGET")
		assert_eq(engine.state.state_hash(), hash_before, "rejected hidden-zone target must not mutate state")
	# Hidden zones are still intact and the directive remains in hand.
	p2 = engine.state.get_player(1)
	assert_true(p2["zones"]["hand"].has(hand_card_id))
	assert_true(p2["zones"]["deck"].has(deck_card_id))
	assert_true(p2["zones"]["operation_zone"].has(op_card_id))
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(dir_id))
