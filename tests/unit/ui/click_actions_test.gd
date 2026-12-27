extends "res://tests/framework/test_case.gd"

const UiActionContext = preload("res://src/ui/action_context.gd")


func _view() -> Dictionary:
	return {
		"viewer_seat": 0,
		"players":
		[
			{"seat": 0, "name": "You", "leader": {"instance_id": 77}},
			{"seat": 1, "name": "AI", "leader": {"instance_id": 88}},
		],
	}


func _cards() -> Dictionary:
	return {
		"10": {"instance_id": 10, "name": "Foundry Hand", "kind": "unit", "zone": "hand", "owner_seat": 0},
		"20":
		{
			"instance_id": 20,
			"name": "Own Unit",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"21":
		{
			"instance_id": 21,
			"name": "Enemy Unit",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"22":
		{
			"instance_id": 22,
			"name": "Own Unit 2",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"30": {"instance_id": 30, "name": "Forge Barrage", "kind": "directive", "zone": "hand", "owner_seat": 0},
		"40": {"instance_id": 40, "name": "Trap", "kind": "operation", "zone": "hand", "owner_seat": 0},
		"77":
		{
			"instance_id": 77,
			"name": "Foreman Halden",
			"kind": "leader",
			"zone": "leader_zone",
			"owner_seat": 0,
		},
	}


func _legal() -> Array:
	return [
		{"actor": 0, "type": "deploy_unit", "payload": {"instance_id": 10, "payment": {}}},
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 10, "resource_faction": "industry"}},
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 10, "resource_faction": "commerce"}},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 30, "payment": {}, "targets": [{"instance_id": 21}]},
		},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 20, "ability_index": 0, "payment": {}, "targets": [{"instance_id": 21}]},
		},
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload": {"attackers": [{"instance_id": 20, "target_seat": 1}]},
		},
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload":
			{
				"attackers":
				[
					{"instance_id": 20, "target_seat": 1},
					{"instance_id": 22, "target_seat": 1},
				]
			},
		},
		{
			"actor": 0,
			"type": "assign_blockers",
			"payload": {"assignments": [{"blocker_instance_id": 20, "attacker_instance_id": 21}]},
		},
		{"actor": 0, "type": "deploy_leader", "payload": {"payment": {}}},
		{"actor": 0, "type": "set_operation", "payload": {"instance_id": 40, "payment": {}}},
	]


func test_click_actions_for_hand_card_include_every_way_to_play_it() -> void:
	var actions := UiActionContext.source_actions_for_card(_legal(), _view(), _cards(), 10)
	assert_eq(actions.size(), 3, "deploy + both process colors should appear")
	var types: Array = []
	for action in actions:
		types.append(str((action as Dictionary).get("type", "")))
	assert_true(types.has("deploy_unit"))
	assert_eq(types.count("process_card"), 2)
	assert_eq(types[0], "deploy_unit", "primary play action should be listed before processing choices")
	assert_true(
		UiActionContext.direct_source_action(_legal(), _view(), _cards(), 10).is_empty(),
		"ambiguous card actions must open a menu, not auto-run"
	)


func test_click_actions_for_single_action_cards_can_run_directly() -> void:
	var legal := _legal()
	var view := _view()
	var cards := _cards()
	assert_eq(
		str(UiActionContext.direct_source_action(legal, view, cards, 77).get("type", "")),
		"deploy_leader",
		"a Leader with only deploy available should click-to-deploy directly"
	)
	assert_eq(str(UiActionContext.direct_source_action(legal, view, cards, 30).get("type", "")), "play_directive")
	assert_eq(str(UiActionContext.direct_source_action(legal, view, cards, 40).get("type", "")), "set_operation")
	assert_true(UiActionContext.direct_source_action(legal, view, cards, 21).is_empty())
	assert_true(UiActionContext.direct_source_action(legal, view, cards, -1).is_empty())


func test_click_actions_for_battlefield_card_include_abilities_and_singles() -> void:
	var actions := UiActionContext.source_actions_for_card(_legal(), _view(), _cards(), 20)
	var types: Array = []
	for action in actions:
		types.append(str((action as Dictionary).get("type", "")))
	assert_true(types.has("activate_ability"))
	assert_true(types.has("declare_attackers"), "single-attacker declaration should appear")
	assert_true(types.has("assign_blockers"))
	for action in actions:
		var a: Dictionary = action
		if str(a.get("type", "")) == "declare_attackers":
			var attackers = a.get("payload", {}).get("attackers", [])
			assert_eq((attackers as Array).size(), 1, "multi-attacker combo should not flood click menu")


func test_auto_end_phase_helper_only_triggers_when_no_meaningful_actions() -> void:
	var view := {"active_seat": 0, "pending_decision": {}, "game_over": false}
	var end_action := {"actor": 0, "type": "end_phase", "payload": {}}
	var concede := {"actor": 0, "type": "concede", "payload": {}}
	var only_end := UiActionContext.auto_end_phase_action([end_action, concede], view, 0)
	assert_eq(str(only_end.get("type", "")), "end_phase", "only end_phase/concede should auto-advance")
	var process_action := {"actor": 0, "type": "process_card", "payload": {"instance_id": 1}}
	assert_true(
		UiActionContext.auto_end_phase_action([end_action, process_action, concede], view, 0).is_empty(),
		"real actions must stop auto-advance"
	)
	var deploy_action := {"actor": 0, "type": "deploy_unit", "payload": {"instance_id": 1}}
	assert_true(UiActionContext.auto_end_phase_action([end_action, deploy_action], view, 0).is_empty())
	var pending_view := {"active_seat": 0, "pending_decision": {"type": "ability_trigger"}, "game_over": false}
	assert_true(
		UiActionContext.auto_end_phase_action([end_action], pending_view, 0).is_empty(),
		"pending decisions must not auto-end phase"
	)
	var opponent_view := {"active_seat": 1, "pending_decision": {}, "game_over": false}
	assert_true(UiActionContext.auto_end_phase_action([end_action], opponent_view, 0).is_empty())
	var over_view := {"active_seat": 0, "pending_decision": {}, "game_over": true}
	assert_true(UiActionContext.auto_end_phase_action([end_action], over_view, 0).is_empty())
	var start_action := {"actor": 0, "type": "start_match", "payload": {}}
	assert_true(UiActionContext.auto_end_phase_action([start_action], view, 0).is_empty())
	assert_true(UiActionContext.auto_end_phase_action([concede], view, 0).is_empty())


func test_click_actions_exclude_actions_only_targeting_the_card() -> void:
	var cards := _cards()
	var enemy_actions := UiActionContext.source_actions_for_card(_legal(), _view(), cards, 21)
	assert_eq(enemy_actions.size(), 0, "clicking an enemy card should not offer your own actions targeting it")
	var leader_actions := UiActionContext.source_actions_for_card(_legal(), _view(), cards, 77)
	assert_eq(leader_actions.size(), 1)
	assert_eq(str((leader_actions[0] as Dictionary).get("type", "")), "deploy_leader")
	var directive_actions := UiActionContext.source_actions_for_card(_legal(), _view(), cards, 30)
	assert_eq(directive_actions.size(), 1)
	assert_eq(str((directive_actions[0] as Dictionary).get("type", "")), "play_directive")
	var op_actions := UiActionContext.source_actions_for_card(_legal(), _view(), cards, 40)
	assert_eq(op_actions.size(), 1)
	assert_eq(str((op_actions[0] as Dictionary).get("type", "")), "set_operation")
