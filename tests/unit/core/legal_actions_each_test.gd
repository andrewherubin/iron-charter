extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _config() -> Dictionary:
	var p1_deck: Array = []
	for i in range(8):
		p1_deck.append({"card_id": "u_%d" % i, "name": "U%d" % i, "kind": "unit", "factions": ["industry"]})
	var p2_deck: Array = []
	for i in range(8):
		p2_deck.append({"card_id": "m_%d" % i, "name": "M%d" % i, "kind": "unit", "factions": ["military"]})
	return {
		"match_id": "legal_each",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func _start_to_dev(engine) -> void:
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))


func _manual_unit(iid: int, seat: int, faction: String, abilities: Array = []) -> Dictionary:
	return {
		"instance_id": iid,
		"card_id": "c%d" % iid,
		"name": "C%d" % iid,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"base_power": 1,
		"base_toughness": 2,
		"abilities": abilities,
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


func test_each_directive_and_ability_need_at_least_one_legal_target() -> void:
	var engine = GameEngineScript.create_match(_config())
	_start_to_dev(engine)
	var p1 = engine.state.get_player(0)
	# Add an each-damage directive to P1 hand.
	var dir := {
		"instance_id": 850,
		"card_id": "dir_each",
		"name": "DirEach",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"abilities": [],
		"abilities_used": {},
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "hand",
		"face_up": true,
		"ready": false,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [{"op": "deal_damage", "amount": 1, "each": true, "target": {"scope": "opposing_unit"}}],
		"trigger": "",
		"may": false,
	}
	engine.state.card_instances["850"] = dir
	p1["zones"]["hand"].append(850)
	# Also add a P1 unit with an activated each-damage ability.
	var ability := {
		"kind": "activated",
		"name": "Sweep",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "deal_damage", "amount": 1, "each": true, "target": {"scope": "opposing_unit"}}],
		"once_per_turn": true,
		"timing": "development",
	}
	var unit := _manual_unit(851, 0, "industry", [ability])
	engine.state.card_instances["851"] = unit
	p1["zones"]["battlefield"].append(851)
	# No opposing units yet: neither action is offered.
	var before_legal: Array = LegalActionsScript.list_legal_actions(engine)
	for a in before_legal:
		var t := str(a.get("type", ""))
		if t == "play_directive" and int(a.get("payload", {}).get("instance_id", -1)) == 850:
			assert_true(false, "each directive with no legal targets must not be offered")
		if t == "activate_ability" and int(a.get("payload", {}).get("instance_id", -1)) == 851:
			assert_true(false, "each ability with no legal targets must not be offered")
	# Add an opposing unit -> both actions become offered and resolve.
	var p2 = engine.state.get_player(1)
	engine.state.card_instances["860"] = _manual_unit(860, 1, "military")
	engine.state.card_instances["860"]["toughness"] = 3
	engine.state.card_instances["860"]["base_toughness"] = 3
	p2["zones"]["battlefield"].append(860)
	var after_legal: Array = LegalActionsScript.list_legal_actions(engine)
	var has_dir := false
	var has_ability := false
	for a2 in after_legal:
		var t2 := str(a2.get("type", ""))
		if t2 == "play_directive" and int(a2.get("payload", {}).get("instance_id", -1)) == 850:
			has_dir = true
		if t2 == "activate_ability" and int(a2.get("payload", {}).get("instance_id", -1)) == 851:
			has_ability = true
	assert_true(has_dir, "each directive offered when targets exist")
	assert_true(has_ability, "each ability offered when targets exist")
	var play = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": 850, "payment": {}},
			}
		)
	)
	assert_true(play.get("ok", false), "each directive should resolve: %s" % str(play))
	assert_eq(int(engine.state.card_instances["860"]["damage"]), 1)
	var act = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": 851, "ability_index": 0, "payment": {}},
			}
		)
	)
	assert_true(act.get("ok", false), "each ability should activate: %s" % str(act))
	assert_eq(int(engine.state.card_instances["860"]["damage"]), 2)
