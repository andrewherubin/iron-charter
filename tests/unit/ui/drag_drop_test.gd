extends "res://tests/framework/test_case.gd"

const UiDragDrop = preload("res://src/ui/drag_drop.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _view() -> Dictionary:
	return {
		"viewer_seat": 0,
		"players":
		[
			{"seat": 0, "name": "You", "primary_faction": "industry"},
			{"seat": 1, "name": "AI", "primary_faction": "military"},
		],
	}


func _cards() -> Dictionary:
	return {
		"10":
		{
			"instance_id": 10,
			"card_id": "u_hand",
			"name": "Foundry Hand",
			"kind": "unit",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
			"cost": {"generic": 1, "pips": {"industry": 1}},
		},
		"11":
		{
			"instance_id": 11,
			"card_id": "i_hand",
			"name": "Workshop",
			"kind": "infrastructure",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"12":
		{
			"instance_id": 12,
			"name": "Forge Barrage",
			"kind": "directive",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"13":
		{
			"instance_id": 13,
			"name": "Production Surge",
			"kind": "directive",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"14":
		{
			"instance_id": 14,
			"name": "Overpressure Trap",
			"kind": "operation",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"15":
		{
			"instance_id": 15,
			"name": "Emergency Refit",
			"kind": "directive",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"20":
		{
			"instance_id": 20,
			"name": "Own Unit",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
			"power": 2,
			"toughness": 2,
		},
		"21":
		{
			"instance_id": 21,
			"name": "Enemy Unit",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 1,
			"controller_seat": 1,
			"power": 2,
			"toughness": 2,
		},
		"22":
		{
			"instance_id": 22,
			"name": "Enemy Office",
			"kind": "infrastructure",
			"zone": "battlefield",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"23":
		{
			"instance_id": 23,
			"name": "Regulator",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
			"power": 2,
			"toughness": 3,
		},
		"24":
		{
			"instance_id": 24,
			"name": "Foreman Halden",
			"kind": "leader",
			"zone": "leader_zone",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"25":
		{
			"instance_id": 25,
			"name": "Enemy Attacker",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"26":
		{
			"instance_id": 26,
			"name": "Own Blocker",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
		},
	}


func _legal() -> Array:
	return [
		{"actor": 0, "type": "deploy_unit", "payload": {"instance_id": 10, "payment": {}}},
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 10, "resource_faction": "industry"}},
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 10, "resource_faction": "commerce"}},
		{"actor": 0, "type": "deploy_infrastructure", "payload": {"instance_id": 11, "payment": {}}},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 12, "payment": {}, "targets": [{"seat": 1}]},
		},
		{"actor": 0, "type": "play_directive", "payload": {"instance_id": 13, "payment": {}}},
		{"actor": 0, "type": "set_operation", "payload": {"instance_id": 14, "payment": {}}},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 15, "payment": {}, "targets": [{"instance_id": 20}]},
		},
		{"actor": 0, "type": "deploy_leader", "payload": {"payment": {}}},
		{"actor": 0, "type": "activate_doctrine", "payload": {"payment": {}, "targets": [{"instance_id": 21}]}},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 23, "ability_index": 0, "payment": {}, "targets": [{"instance_id": 21}]},
		},
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload": {"attackers": [{"instance_id": 20, "target_seat": 1}]},
		},
		{
			"actor": 0,
			"type": "assign_blockers",
			"payload": {"assignments": [{"blocker_instance_id": 26, "attacker_instance_id": 25}]},
		},
	]


func _payload(cards: Dictionary, instance_id: int) -> Dictionary:
	var card: Dictionary = cards[str(instance_id)]
	return UiDragDrop.card_payload(card, {}, instance_id, 0, "player")


func _doctrine_payload() -> Dictionary:
	return UiDragDrop.doctrine_payload(0, {"name": "Assembly Line"}, "player")


func _zone(zone_id: String) -> Dictionary:
	return UiDragDrop.zone_target(zone_id, _view(), 0)


func _card_target(instance_id: int, cards: Dictionary) -> Dictionary:
	return UiDragDrop.card_target(instance_id, cards, 0)


func _resolve(payload: Dictionary, target: Dictionary) -> Dictionary:
	var cards := _cards()
	return UiDragDrop.resolve_drop(_legal(), _view(), cards, {}, payload, target)


func test_drag_payload_helpers_build_and_identify_payloads() -> void:
	var cards := _cards()
	var payload := _payload(cards, 10)
	assert_true(UiDragDrop.is_drag_payload(payload))
	assert_eq(UiDragDrop.payload_kind(payload), "card")
	assert_eq(UiDragDrop.payload_name(payload), "Foundry Hand")
	assert_false(UiDragDrop.is_drag_payload({"type": "other"}))
	assert_eq(UiDragDrop.payload_name({}), "Card")
	var doc := _doctrine_payload()
	assert_true(UiDragDrop.is_drag_payload(doc))
	assert_eq(UiDragDrop.payload_kind(doc), "doctrine")
	assert_eq(UiDragDrop.payload_name(doc), "Assembly Line")
	assert_eq(UiDragDrop.payload_name(UiDragDrop.doctrine_payload(0, {})), "Doctrine")


func test_drop_target_context_helpers() -> void:
	var cards := _cards()
	var units := UiDragDrop.zone_target("player_units", _view(), 0)
	assert_eq(units.get("seat"), 0)
	assert_eq(units.get("section"), "units")
	assert_eq(units.get("side"), "player")
	var chip := UiDragDrop.zone_target("player_resource:industry", _view(), 0)
	assert_eq(chip.get("section"), "resource")
	assert_eq(chip.get("resource_faction"), "industry")
	assert_true(str(chip.get("label", "")).contains("Industry"))
	var opponent := UiDragDrop.zone_target("opponent_units", _view(), 0)
	assert_eq(opponent.get("seat"), 1)
	assert_eq(opponent.get("side"), "opponent")
	var play := UiDragDrop.zone_target("player_play", _view(), 0)
	assert_eq(play.get("section"), "play")
	var card_target := UiDragDrop.card_target(21, cards, 0)
	assert_eq(card_target.get("instance_id"), 21)
	assert_eq(card_target.get("seat"), 1)
	assert_eq(card_target.get("section"), "units")
	assert_eq(card_target.get("side"), "opponent")
	assert_eq(UiDragDrop.zone_id_for_card_section(card_target), "opponent_units")
	assert_eq(UiDragDrop.section_for_card(cards["24"]), "leader")
	assert_eq(UiDragDrop.section_for_card(cards["22"]), "infrastructure")


func test_deployed_leader_belongs_to_units_section() -> void:
	var cards := _cards()
	var deployed: Dictionary = (cards["24"] as Dictionary).duplicate(true)
	deployed["instance_id"] = 27
	deployed["zone"] = "battlefield"
	cards["27"] = deployed
	assert_eq(UiDragDrop.section_for_card(deployed), "units", "deployed Leader is a battlefield unit")
	var target := UiDragDrop.card_target(27, cards, 0)
	assert_eq(target.get("section"), "units")
	assert_eq(target.get("side"), "player")
	assert_eq(UiDragDrop.zone_id_for_card_section(target), "player_units")
	assert_eq(UiDragDrop.section_for_card(cards["24"]), "leader", "Leader Zone Leader stays in Leader section")


func test_hand_card_drop_routing_for_all_card_types() -> void:
	var cards := _cards()
	var unit := _payload(cards, 10)
	var deployed := _resolve(unit, _zone("player_units"))
	assert_true(deployed.get("ok", false), str(deployed))
	assert_eq(str(deployed["action"].get("type", "")), "deploy_unit")
	var wrong_zone := _resolve(unit, _zone("player_infrastructure"))
	assert_false(wrong_zone.get("ok", true))
	assert_true(str(wrong_zone.get("message", "")).contains("Units section"))
	var auto := _resolve(unit, _zone("player_play"))
	assert_true(auto.get("ok", false))
	assert_eq(str(auto["action"].get("type", "")), "deploy_unit")
	var process_first := _resolve(unit, _zone("player_resources"))
	assert_true(process_first.get("ok", false))
	assert_eq(str(process_first["action"].get("type", "")), "process_card")
	var process_commerce := _resolve(unit, _zone("player_resource:commerce"))
	assert_true(process_commerce.get("ok", false))
	assert_eq(str(process_commerce["action"]["payload"].get("resource_faction", "")), "commerce")
	var infra := _resolve(_payload(cards, 11), _zone("player_infrastructure"))
	assert_true(infra.get("ok", false))
	assert_eq(str(infra["action"].get("type", "")), "deploy_infrastructure")
	var op := _resolve(_payload(cards, 14), _zone("player_operations"))
	assert_true(op.get("ok", false))
	assert_eq(str(op["action"].get("type", "")), "set_operation")


func test_directive_drop_routing_targets_and_play_zone() -> void:
	var cards := _cards()
	var barrage := _payload(cards, 12)
	var on_player := _resolve(barrage, _zone("opponent_player"))
	assert_true(on_player.get("ok", false), str(on_player))
	assert_eq(str(on_player["action"].get("type", "")), "play_directive")
	assert_eq(int(on_player["action"]["payload"]["targets"][0]["seat"]), 1)
	var on_any_opponent_section := _resolve(barrage, _zone("opponent_units"))
	assert_true(on_any_opponent_section.get("ok", false))
	var wrong_side := _resolve(barrage, _zone("player_units"))
	assert_false(wrong_side.get("ok", true))
	assert_true(str(wrong_side.get("message", "")).contains("highlighted target"))
	var untargeted := _payload(cards, 13)
	assert_false(_resolve(untargeted, _zone("opponent_units")).get("ok", true))
	var play_zone := _resolve(untargeted, _zone("player_play"))
	assert_true(play_zone.get("ok", false))
	assert_eq(int(play_zone["action"]["payload"].get("instance_id", -1)), 13)
	var refit := _payload(cards, 15)
	var own_unit_target := _resolve(refit, _card_target(20, cards))
	assert_true(own_unit_target.get("ok", false), str(own_unit_target))
	assert_eq(int(own_unit_target["action"]["payload"]["targets"][0]["instance_id"]), 20)
	assert_false(_resolve(refit, _card_target(21, cards)).get("ok", true))


func test_leader_doctrine_and_battlefield_drops() -> void:
	var cards := _cards()
	var leader := _payload(cards, 24)
	var deploy := _resolve(leader, _zone("player_leader"))
	assert_true(deploy.get("ok", false), str(deploy))
	assert_eq(str(deploy["action"].get("type", "")), "deploy_leader")
	assert_true(_resolve(leader, _zone("player_play")).get("ok", false))
	assert_false(_resolve(leader, _zone("opponent_leader")).get("ok", true))
	var doctrine := _doctrine_payload()
	var doc_unit := _resolve(doctrine, _card_target(21, cards))
	assert_true(doc_unit.get("ok", false), str(doc_unit))
	assert_eq(str(doc_unit["action"].get("type", "")), "activate_doctrine")
	assert_false(_resolve(doctrine, _zone("opponent_player")).get("ok", true))
	assert_true(_resolve(doctrine, _zone("player_doctrine")).get("ok", false) == false)
	var doc_play := _resolve(doctrine, _zone("player_play"))
	assert_true(doc_play.get("ok", false), str(doc_play))
	assert_eq(str(doc_play["action"].get("type", "")), "activate_doctrine")
	var regulator := _payload(cards, 23)
	var ability := _resolve(regulator, _card_target(21, cards))
	assert_true(ability.get("ok", false), str(ability))
	assert_eq(str(ability["action"].get("type", "")), "activate_ability")
	assert_false(_resolve(regulator, _card_target(20, cards)).get("ok", true))
	var attack := _resolve(_payload(cards, 20), _zone("opponent_player"))
	assert_true(attack.get("ok", false), str(attack))
	assert_eq(str(attack["action"].get("type", "")), "declare_attackers")
	var block := _resolve(_payload(cards, 26), _card_target(25, cards))
	assert_true(block.get("ok", false), str(block))
	assert_eq(str(block["action"].get("type", "")), "assign_blockers")
	var bad_block := _resolve(_payload(cards, 26), _card_target(20, cards))
	assert_false(bad_block.get("ok", true))
	assert_false(_resolve({"type": "bad"}, _zone("player_units")).get("ok", true))


func test_real_engine_legal_actions_resolve_drag_drop() -> void:
	var config := {
		"match_id": "drag_integration",
		"seed": 5,
		"players":
		[
			{
				"name": "You",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "drag_bolt",
						"name": "Forge Barrage",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects":
						[
							{
								"op": "deal_damage_to_player",
								"amount": 2,
								"target": {"scope": "any_opponent", "min": 1, "max": 1, "optional": false},
							}
						],
					},
					{
						"card_id": "drag_bolt",
						"name": "Forge Barrage",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects":
						[
							{
								"op": "deal_damage_to_player",
								"amount": 2,
								"target": {"scope": "any_opponent", "min": 1, "max": 1, "optional": false},
							}
						],
					},
					{
						"card_id": "drag_bolt",
						"name": "Forge Barrage",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects":
						[
							{
								"op": "deal_damage_to_player",
								"amount": 2,
								"target": {"scope": "any_opponent", "min": 1, "max": 1, "optional": false},
							}
						],
					},
					{
						"card_id": "drag_bolt",
						"name": "Forge Barrage",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects":
						[
							{
								"op": "deal_damage_to_player",
								"amount": 2,
								"target": {"scope": "any_opponent", "min": 1, "max": 1, "optional": false},
							}
						],
					},
					{
						"card_id": "drag_unit",
						"name": "Foundry Hand",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1,
					},
					{
						"card_id": "drag_unit",
						"name": "Foundry Hand",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1,
					},
					{
						"card_id": "drag_unit",
						"name": "Foundry Hand",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1,
					},
				],
			},
			{
				"name": "AI",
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
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var view: Dictionary = engine.get_player_view(0)
	var cards: Dictionary = UiBoardView.card_lookup(view)
	var legal: Array = UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(engine), 0)
	var bolt_iid := -1
	var unit_iid := -1
	for raw_card in view["you"]["zones"]["hand"]["cards"] as Array:
		var card: Dictionary = raw_card
		if str(card.get("card_id", "")) == "drag_bolt" and bolt_iid < 0:
			bolt_iid = int(card.get("instance_id", -1))
		elif str(card.get("card_id", "")) == "drag_unit" and unit_iid < 0:
			unit_iid = int(card.get("instance_id", -1))
	assert_true(unit_iid >= 0, "unit should be in opening hand")
	assert_true(bolt_iid >= 0, "directive should be in opening hand")
	var unit_card: Dictionary = cards.get(str(unit_iid), {})
	var unit_payload := UiDragDrop.card_payload(unit_card, {}, unit_iid, 0, "player")
	var unit_result := UiDragDrop.resolve_drop(
		legal, view, cards, {}, unit_payload, UiDragDrop.zone_target("player_units", view, 0)
	)
	assert_true(unit_result.get("ok", false), "real deploy drop should resolve: %s" % str(unit_result))
	assert_eq(str(unit_result["action"].get("type", "")), "deploy_unit")
	var bolt_card: Dictionary = cards.get(str(bolt_iid), {})
	var bolt_payload := UiDragDrop.card_payload(bolt_card, {}, bolt_iid, 0, "player")
	var bolt_result := UiDragDrop.resolve_drop(
		legal, view, cards, {}, bolt_payload, UiDragDrop.zone_target("opponent_player", view, 0)
	)
	assert_true(bolt_result.get("ok", false), "real directive drop should resolve: %s" % str(bolt_result))
	assert_eq(str(bolt_result["action"].get("type", "")), "play_directive")
	var submit := engine.submit_action(_with_action_id(engine, bolt_result["action"]))
	assert_true(submit.get("ok", false), "resolved directive action should submit: %s" % str(submit))
	assert_eq(int(engine.state.get_player(1).get("life", 30)), 28)


func _with_action_id(engine, action: Dictionary) -> Dictionary:
	var copy: Dictionary = action.duplicate(true)
	copy["action_id"] = int(engine.state.next_action_id)
	return copy
