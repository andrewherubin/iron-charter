extends "res://tests/framework/test_case.gd"

const UiActionView = preload("res://src/ui/action_view.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func test_actions_for_actor_and_without_type() -> void:
	var legal := [
		{"actor": 0, "type": "concede", "payload": {}},
		{"actor": 1, "type": "concede", "payload": {}},
		{"actor": 0, "type": "end_phase", "payload": {}},
		{"actor": 1, "type": "assign_blockers", "payload": {"assignments": []}},
		{"actor": 0, "type": "declare_attackers", "payload": {"attackers": []}},
	]
	var for_zero: Array = UiActionView.actions_for_actor(legal, 0)
	assert_eq(for_zero.size(), 3)
	for action in for_zero:
		assert_eq(int(action.get("actor", -1)), 0)
	var for_one: Array = UiActionView.actions_for_actor(legal, 1)
	assert_eq(for_one.size(), 2)
	for action in for_one:
		assert_eq(int(action.get("actor", -1)), 1)
	assert_eq(UiActionView.actions_for_actor(legal, 5).size(), 0)
	var without_declares: Array = UiActionView.without_type(for_zero, "declare_attackers")
	assert_eq(without_declares.size(), 2)
	for action in without_declares:
		assert_ne(str(action.get("type", "")), "declare_attackers")


func test_deciding_seat_for_pending_decisions() -> void:
	assert_eq(UiActionView.deciding_seat(null), -1)
	var engine = GameEngineScript.new()
	engine.state.active_seat = 1
	assert_eq(UiActionView.deciding_seat(engine.state), 1)
	engine.state.pending_decision = {"type": "operation_trigger", "seat": 0}
	assert_eq(UiActionView.deciding_seat(engine.state), 0)
	engine.state.pending_decision = {"type": "ability_trigger", "seat": 1}
	assert_eq(UiActionView.deciding_seat(engine.state), 1)
	engine.state.pending_decision = {"type": "trigger_order", "seat": 0}
	assert_eq(UiActionView.deciding_seat(engine.state), 0)
	engine.state.pending_decision = {
		"type": "combat",
		"step": "blocks",
		"attacker_seat": 0,
		"pending_defenders": [1, 0],
	}
	assert_eq(UiActionView.deciding_seat(engine.state), 1)
	engine.state.pending_decision["pending_defenders"] = [0]
	assert_eq(UiActionView.deciding_seat(engine.state), 0)
	engine.state.pending_decision["pending_defenders"] = []
	assert_eq(UiActionView.deciding_seat(engine.state), 0)
	engine.state.pending_decision = {"type": "combat", "step": "resolve", "attacker_seat": 0}
	assert_eq(UiActionView.deciding_seat(engine.state), 0)


func test_activate_ability_label_includes_card_and_ability() -> void:
	var cards := {
		"5":
		{
			"instance_id": 5,
			"name": "Forge Striker",
			"kind": "unit",
			"card_id": "test_card",
			"cost": {"generic": 1, "pips": {"industry": 1}},
			"abilities": [{"name": "Strike", "kind": "activated"}],
		},
		"6": {"instance_id": 6, "name": "Mystery Unit", "kind": "unit", "card_id": "def_card", "abilities": []},
	}
	var content := {
		"cards_by_id": {"def_card": {"abilities": [{"name": "From Def", "kind": "activated"}]}},
	}
	var action := {
		"actor": 0,
		"type": "activate_ability",
		"payload":
		{
			"instance_id": 5,
			"ability_index": 0,
			"payment": {"industry": 1},
			"targets": [{"seat": 1}],
		},
	}
	var label: String = UiActionView.action_label(action, cards, content)
	assert_true(label.contains("activate_ability"))
	assert_true(label.contains("Forge Striker"))
	assert_true(label.contains("Strike"))
	assert_true(label.contains("#0"))
	assert_true(label.contains("P1"))
	assert_true(label.contains("pay:IND1"))
	var fallback_action := {
		"actor": 0,
		"type": "activate_ability",
		"payload": {"instance_id": 6, "ability_index": 0, "payment": {}},
	}
	var fallback_label: String = UiActionView.action_label(fallback_action, cards, content)
	assert_true(fallback_label.contains("Mystery Unit"))
	assert_true(fallback_label.contains("From Def"))
	assert_false(fallback_label.contains("targets:"))
	assert_false(fallback_label.contains("pay:"))


func test_resolve_trigger_and_operation_labels() -> void:
	var cards := {
		"7":
		{
			"instance_id": 7,
			"name": "Guardian",
			"abilities": [{"name": "Retaliate", "kind": "triggered"}],
		},
		"9": {"instance_id": 9, "name": "Ambush", "kind": "operation"},
		"11": {"instance_id": 11, "name": "Forge Recruit", "kind": "unit"},
	}
	var pending_trigger := {
		"type": "ability_trigger",
		"seat": 1,
		"source_instance_id": 7,
		"ability_index": 0,
		"trigger": "attacked",
	}
	var trigger_action := {"actor": 1, "type": "resolve_trigger", "payload": {"targets": [{"seat": 0}]}}
	var trigger_label: String = UiActionView.action_label(trigger_action, cards, {}, pending_trigger)
	assert_true(trigger_label.contains("resolve_trigger"))
	assert_true(trigger_label.contains("Guardian"))
	assert_true(trigger_label.contains("Retaliate"))
	assert_true(trigger_label.contains("#0"))
	assert_true(trigger_label.contains("P0"))
	assert_eq(UiActionView.target_choice_label(trigger_action, cards, {}, pending_trigger), "Target: P0")
	var pending_op := {"type": "operation_trigger", "seat": 0, "instance_id": 9, "trigger": "turn_started"}
	var op_action := {"actor": 0, "type": "resolve_operation", "payload": {"targets": [{"instance_id": 11}]}}
	var op_label: String = UiActionView.action_label(op_action, cards, {}, pending_op)
	assert_true(op_label.contains("resolve_operation"))
	assert_true(op_label.contains("Ambush"))
	assert_true(op_label.contains("Forge Recruit"))
	assert_eq(UiActionView.target_choice_label(op_action, cards, {}, pending_op), "Target: Forge Recruit")
	assert_eq(
		UiActionView.action_label({"actor": 0, "type": "decline_operation", "payload": {}}, cards, {}),
		"decline_operation"
	)
	assert_eq(UiActionView.action_label({"actor": 0, "type": "concede", "payload": {}}, cards, {}), "concede")
	var order_pending := {
		"type": "trigger_order",
		"seat": 0,
		"triggers":
		[
			{
				"index": 0,
				"source_kind": "operation",
				"source_instance_id": 9,
				"ability_index": -1,
				"trigger": "turn_started",
			},
			{
				"index": 1,
				"source_kind": "ability",
				"source_instance_id": 7,
				"ability_index": 0,
				"trigger": "attacked",
			},
		],
	}
	var order_op_action := {"actor": 0, "type": "order_triggers", "payload": {"trigger_index": 0}}
	var order_op_label: String = UiActionView.action_label(order_op_action, cards, {}, order_pending)
	assert_true(order_op_label.contains("Resolve next"))
	assert_true(order_op_label.contains("Ambush"))
	assert_true(order_op_label.contains("turn started"))
	var order_ab_action := {"actor": 0, "type": "order_triggers", "payload": {"trigger_index": 1}}
	var order_ab_label: String = UiActionView.action_label(order_ab_action, cards, {}, order_pending)
	assert_true(order_ab_label.contains("Resolve next"))
	assert_true(order_ab_label.contains("Guardian"))
	assert_true(order_ab_label.contains("Retaliate"))
	assert_true(order_ab_label.contains("attacked"))


func test_target_choice_label_for_empty_or_partial_targets() -> void:
	var cards := {"11": {"instance_id": 11, "name": "Forge Recruit"}}
	var no_targets := {"actor": 0, "type": "resolve_trigger", "payload": {"targets": []}}
	assert_eq(UiActionView.target_choice_label(no_targets, cards, {}), "Confirm")
	var only_empty := {"actor": 0, "type": "resolve_operation", "payload": {"targets": [{}]}}
	assert_eq(UiActionView.target_choice_label(only_empty, cards, {}), "Confirm")
	var partial := {"actor": 0, "type": "resolve_operation", "payload": {"targets": [{}, {"seat": 1}]}}
	assert_eq(UiActionView.target_choice_label(partial, cards, {}), "Target: P1")
	var card_target := {"actor": 0, "type": "play_directive", "payload": {"targets": [{"instance_id": 11}]}}
	assert_eq(UiActionView.target_choice_label(card_target, cards, {}), "Target: Forge Recruit")


func test_grouping_and_group_label_for_target_options() -> void:
	var cards := {
		"7":
		{
			"instance_id": 7,
			"name": "Guardian",
			"abilities": [{"name": "Retaliate", "kind": "triggered"}],
		},
		"5": {"instance_id": 5, "name": "Forge Striker", "abilities": [{"name": "Strike"}]},
	}
	var pending_trigger := {"type": "ability_trigger", "source_instance_id": 7, "ability_index": 0}
	var triggers := [
		{"actor": 1, "type": "resolve_trigger", "payload": {"targets": [{"seat": 0}]}},
		{"actor": 1, "type": "resolve_trigger", "payload": {"targets": [{"seat": 2}]}},
	]
	assert_eq(
		UiPresenter.action_group_key(triggers[0] as Dictionary), UiPresenter.action_group_key(triggers[1] as Dictionary)
	)
	var trigger_groups: Array = UiPresenter.grouped_actions(triggers)
	assert_eq(trigger_groups.size(), 1)
	assert_eq((trigger_groups[0]["actions"] as Array).size(), 2)
	var trigger_header: String = UiActionView.group_label(triggers, cards, {}, pending_trigger)
	assert_true(trigger_header.contains("resolve_trigger"))
	assert_true(trigger_header.contains("Guardian"))
	assert_true(trigger_header.contains("Retaliate"))
	assert_true(trigger_header.contains("(choose target)"))
	var abilities := [
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 5, "ability_index": 0, "payment": {}, "targets": [{"seat": 1}]},
		},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 5, "ability_index": 0, "payment": {}, "targets": [{"seat": 2}]},
		},
	]
	var ability_groups: Array = UiPresenter.grouped_actions(abilities)
	assert_eq(ability_groups.size(), 1)
	var ability_header: String = UiActionView.group_label(abilities, cards, {})
	assert_true(ability_header.contains("activate_ability"))
	assert_true(ability_header.contains("Forge Striker"))
	assert_true(ability_header.contains("Strike"))
	assert_true(ability_header.contains("(choose target)"))


func test_action_matches_selected_card_and_doctrine() -> void:
	var directive := {
		"actor": 0,
		"type": "play_directive",
		"payload": {"instance_id": 3, "payment": {}, "targets": [{"instance_id": 8}]},
	}
	assert_true(UiActionView.action_matches_selected(directive, 3))
	assert_true(UiActionView.action_matches_selected(directive, 8))
	assert_false(UiActionView.action_matches_selected(directive, 9))
	var ability := {
		"actor": 0,
		"type": "activate_ability",
		"payload": {"instance_id": 4, "ability_index": 0, "payment": {}},
	}
	assert_true(UiActionView.action_matches_selected(ability, 4))
	assert_false(UiActionView.action_matches_selected(ability, 8))
	var attack := {
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 12, "target_seat": 1}]},
	}
	assert_true(UiActionView.action_matches_selected(attack, 12))
	var block := {
		"actor": 1,
		"type": "assign_blockers",
		"payload": {"assignments": [{"blocker_instance_id": 13, "attacker_instance_id": 12}]},
	}
	assert_true(UiActionView.action_matches_selected(block, 13))
	assert_true(UiActionView.action_matches_selected(block, 12))
	assert_false(UiActionView.action_matches_selected(block, 14))
	var doctrine := {"actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}}
	assert_true(UiActionView.action_matches_selected(doctrine, -1, 0))
	assert_false(UiActionView.action_matches_selected(doctrine, -1, 1))
	assert_false(UiActionView.action_matches_selected(directive, -1, 0))
