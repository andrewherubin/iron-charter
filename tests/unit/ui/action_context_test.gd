extends "res://tests/framework/test_case.gd"

const UiActionContext = preload("res://src/ui/action_context.gd")


func _view() -> Dictionary:
	var p0 := {
		"seat": 0,
		"name": "You",
		"primary_faction": "industry",
		"life": 30,
		"leader": {"instance_id": 100},
		"doctrine": {"id": "ind_doctrine_1"},
	}
	var p1 := {
		"seat": 1,
		"name": "AI",
		"primary_faction": "military",
		"life": 30,
		"leader": {"instance_id": -1},
		"doctrine": {"id": ""},
	}
	return {
		"active_seat": 0,
		"phase": 3,
		"turn_number": 2,
		"pending_decision": {},
		"players": [p0, p1],
		"you": p0,
	}


func _cards() -> Dictionary:
	return {
		"1":
		{
			"instance_id": 1,
			"name": "Forge Unit",
			"kind": "unit",
			"zone": "hand",
			"card_id": "ind_card_01",
			"factions": ["industry"],
			"cost": {"generic": 1, "pips": {"industry": 1}},
		},
		"2":
		{
			"instance_id": 2,
			"name": "Directive Shot",
			"kind": "directive",
			"zone": "hand",
			"card_id": "ind_card_02",
			"factions": ["industry"],
			"cost": {"generic": 1, "pips": {"industry": 1}},
		},
		"3":
		{
			"instance_id": 3,
			"name": "Dual Threat",
			"kind": "unit",
			"zone": "hand",
			"card_id": "dual_card_01",
			"factions": ["industry", "military"],
			"cost": {"generic": 1, "pips": {}},
		},
		"10":
		{
			"instance_id": 10,
			"name": "Battle Unit",
			"kind": "unit",
			"zone": "battlefield",
			"card_id": "battle_unit",
			"power": 2,
			"toughness": 2,
			"abilities": [{"name": "Strike", "kind": "activated"}],
		},
		"20":
		{
			"instance_id": 20,
			"name": "Target Unit",
			"kind": "unit",
			"zone": "battlefield",
			"card_id": "target_unit",
			"power": 1,
			"toughness": 1,
			"abilities": [],
		},
		"100":
		{
			"instance_id": 100,
			"name": "Foreman Halden",
			"kind": "leader",
			"zone": "leader_zone",
			"card_id": "ind_leader_1",
			"factions": ["industry"],
		},
	}


func _content() -> Dictionary:
	return {
		"doctrines_by_id":
		{
			"ind_doctrine_1":
			{
				"id": "ind_doctrine_1",
				"name": "Assembly Line",
				"faction": "industry",
				"rules_text": "Draw a card.",
			},
		},
		"cards_by_id":
		{
			"ind_card_02":
			{
				"id": "ind_card_02",
				"name": "Directive Shot",
				"abilities": [{"name": "Barrage", "kind": "activated"}],
			},
		},
	}


func _legal() -> Array:
	return [
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 1, "resource_faction": "industry"}},
		{"actor": 0, "type": "deploy_unit", "payload": {"instance_id": 1, "payment": {"industry": 1}}},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 2, "payment": {"industry": 1}, "targets": [{"instance_id": 20}]},
		},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 2, "payment": {"industry": 1}, "targets": [{"seat": 1}]},
		},
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 3, "resource_faction": "industry"}},
		{"actor": 0, "type": "process_card", "payload": {"instance_id": 3, "resource_faction": "military"}},
		{"actor": 0, "type": "deploy_unit", "payload": {"instance_id": 3, "payment": {}}},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 10, "ability_index": 0, "payment": {}, "targets": [{"seat": 1}]},
		},
		{"actor": 0, "type": "deploy_leader", "payload": {"payment": {"industry": 2}}},
		{
			"actor": 0,
			"type": "activate_doctrine",
			"payload": {"payment": {"industry": 1}, "targets": [{"instance_id": 20}]},
		},
		{"actor": 0, "type": "end_phase", "payload": {}},
		{"actor": 0, "type": "concede", "payload": {}},
		{"actor": 1, "type": "concede", "payload": {}},
	]


func test_primary_and_secondary_classification() -> void:
	var legal := _legal()
	legal.append({"actor": 0, "type": "skip_blocks", "payload": {}})
	legal.append({"actor": 0, "type": "resolve_combat", "payload": {}})
	legal.append({"actor": 0, "type": "resolve_operation", "payload": {"targets": []}})
	legal.append({"actor": 0, "type": "decline_operation", "payload": {}})
	legal.append({"actor": 0, "type": "resolve_trigger", "payload": {"targets": []}})
	legal.append({"actor": 0, "type": "start_match", "payload": {}})
	var primary := UiActionContext.primary_actions(legal)
	var primary_types: Array = []
	for action in primary:
		primary_types.append(str((action as Dictionary).get("type", "")))
	assert_eq(
		primary_types,
		[
			"end_phase",
			"skip_blocks",
			"resolve_combat",
			"resolve_operation",
			"decline_operation",
			"resolve_trigger",
			"start_match",
		]
	)
	var secondary := UiActionContext.secondary_actions(legal)
	assert_eq(secondary.size(), legal.size() - primary.size())
	for action in secondary:
		var action_type := str((action as Dictionary).get("type", ""))
		assert_false(action_type in primary_types, "%s should not be secondary" % action_type)
	assert_eq(UiActionContext.primary_actions([]).size(), 0)
	assert_eq(UiActionContext.secondary_actions([]).size(), 0)


func test_playable_ids_lists_cards_and_doctrine_seats() -> void:
	var playable := UiActionContext.playable_ids(_legal(), _view())
	assert_eq(playable.get("cards", []), [1, 2, 3, 10, 100])
	assert_eq(playable.get("doctrines", []), [0])
	var empty := UiActionContext.playable_ids([], _view())
	assert_eq(empty.get("cards", [1]), [])
	assert_eq(empty.get("doctrines", [1]), [])
	var other_actor := [
		{"actor": 1, "type": "concede", "payload": {}},
		{"actor": 1, "type": "activate_doctrine", "payload": {"payment": {}}},
	]
	var opponent_only := UiActionContext.playable_ids(other_actor, _view())
	assert_eq(opponent_only.get("cards", [1]), [])
	assert_eq(opponent_only.get("doctrines", []), [1])


func test_actions_for_card_and_direct_card_action_ambiguity() -> void:
	var view := _view()
	var cards := _cards()
	var legal := _legal()
	assert_eq(UiActionContext.actions_for_card(legal, view, cards, 1).size(), 2)
	assert_eq(UiActionContext.direct_card_action(legal, view, cards, 1), {})
	assert_eq(UiActionContext.actions_for_card(legal, view, cards, 2).size(), 2)
	assert_eq(UiActionContext.direct_card_action(legal, view, cards, 2), {})
	assert_eq(UiActionContext.actions_for_card(legal, view, cards, 3).size(), 3)
	assert_eq(UiActionContext.direct_card_action(legal, view, cards, 3), {})
	var ability_actions := UiActionContext.actions_for_card(legal, view, cards, 10)
	assert_eq(ability_actions.size(), 1)
	assert_eq(str((ability_actions[0] as Dictionary).get("type", "")), "activate_ability")
	assert_eq(
		str((UiActionContext.direct_card_action(legal, view, cards, 10) as Dictionary).get("type", "")),
		"activate_ability"
	)
	var leader_actions := UiActionContext.actions_for_card(legal, view, cards, 100)
	assert_eq(leader_actions.size(), 1)
	assert_eq(str((leader_actions[0] as Dictionary).get("type", "")), "deploy_leader")
	assert_eq(
		str((UiActionContext.direct_card_action(legal, view, cards, 100) as Dictionary).get("type", "")),
		"deploy_leader"
	)
	assert_eq(UiActionContext.actions_for_card(legal, view, cards, 20).size(), 2)
	var unmatched := [
		{"actor": 0, "type": "activate_ability", "payload": {"instance_id": 10, "ability_index": 0}},
		{"actor": 0, "type": "concede", "payload": {}},
	]
	assert_eq(UiActionContext.actions_for_card(unmatched, view, cards, 999).size(), 0)
	assert_eq(UiActionContext.direct_card_action(unmatched, view, cards, 999), {})
	assert_eq(UiActionContext.direct_card_action(unmatched, view, cards, -1), {})
	assert_eq(
		str((UiActionContext.direct_card_action(unmatched, view, cards, 10) as Dictionary).get("type", "")),
		"activate_ability"
	)


func test_actions_for_doctrine_and_selection() -> void:
	var legal := _legal()
	var view := _view()
	var cards := _cards()
	var doctrine_actions := UiActionContext.actions_for_doctrine(legal, 0)
	assert_eq(doctrine_actions.size(), 1)
	assert_eq(str((doctrine_actions[0] as Dictionary).get("type", "")), "activate_doctrine")
	assert_eq(UiActionContext.actions_for_doctrine(legal, 1).size(), 0)
	assert_eq(UiActionContext.actions_for_selection(legal, view, cards, -1, 0).size(), 1)
	assert_eq(UiActionContext.actions_for_selection(legal, view, cards, -1, 1).size(), 0)
	assert_eq(UiActionContext.actions_for_selection(legal, view, cards, 1, -1).size(), 2)
	assert_eq(UiActionContext.actions_for_selection(legal, view, cards, -1, -1).size(), 0)


func test_friendly_labels_for_card_doctrine_ability_and_combat_actions() -> void:
	var view := _view()
	var cards := _cards()
	var content := _content()
	var legal := _legal()
	assert_eq(
		UiActionContext.friendly_label(legal[0] as Dictionary, cards, content, view), "Process Forge Unit for Industry"
	)
	assert_eq(UiActionContext.friendly_label(legal[1] as Dictionary, cards, content, view), "Deploy Forge Unit")
	assert_eq(
		UiActionContext.friendly_label(legal[2] as Dictionary, cards, content, view),
		"Play Directive Directive Shot → Target Unit"
	)
	assert_eq(
		UiActionContext.friendly_label(legal[9] as Dictionary, cards, content, view),
		"Activate Doctrine Assembly Line → Target Unit"
	)
	assert_eq(
		UiActionContext.friendly_label(legal[7] as Dictionary, cards, content, view),
		"Activate Battle Unit: Strike → P1"
	)
	assert_eq(
		UiActionContext.friendly_label(legal[8] as Dictionary, cards, content, view), "Deploy Leader Foreman Halden"
	)
	assert_eq(
		UiActionContext.friendly_label({"actor": 0, "type": "concede", "payload": {}}, cards, content, view),
		"Concede Match"
	)
	assert_eq(
		UiActionContext.friendly_label(
			{"actor": 0, "type": "set_operation", "payload": {"instance_id": 2}}, cards, content, view
		),
		"Set Operation Directive Shot"
	)
	var attack := {
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 10, "target_seat": 1}]},
	}
	assert_eq(UiActionContext.friendly_label(attack, cards, content, view), "Attack with Battle Unit → P1")
	var block := {
		"actor": 0,
		"type": "assign_blockers",
		"payload": {"assignments": [{"blocker_instance_id": 20, "attacker_instance_id": 10}]},
	}
	assert_eq(UiActionContext.friendly_label(block, cards, content, view), "Block with Target Unit blocks Battle Unit")
	assert_eq(
		UiActionContext.friendly_label(
			{"actor": 0, "type": "resolve_trigger", "payload": {"targets": [{"seat": 1}]}}, cards, content, view
		),
		"Resolve Trigger → P1"
	)
	assert_eq(
		UiActionContext.friendly_label({"actor": 0, "type": "decline_operation", "payload": {}}, cards, content, view),
		"Decline Operation"
	)


func test_primary_label_for_phases_prompts_and_combat() -> void:
	var cards := _cards()
	var content := _content()
	var end_action := {"actor": 0, "type": "end_phase", "payload": {}}
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 1), "End Start Phase")
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 2), "End Draw Phase")
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 3), "End Development")
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 4), "End Combat")
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 5), "End Post-Combat Development")
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 6), "End Turn")
	assert_eq(UiActionContext.primary_label(end_action, cards, content, {}, 0), "End Phase")
	assert_eq(
		UiActionContext.primary_label({"actor": 0, "type": "start_match", "payload": {}}, cards, content, {}, 0),
		"Start Match"
	)
	assert_eq(
		UiActionContext.primary_label({"actor": 0, "type": "skip_blocks", "payload": {}}, cards, content, {}, 4),
		"Skip Blocks"
	)
	assert_eq(
		UiActionContext.primary_label({"actor": 0, "type": "resolve_combat", "payload": {}}, cards, content, {}, 4),
		"Resolve Combat"
	)
	assert_eq(
		UiActionContext.primary_label(
			{"actor": 0, "type": "resolve_operation", "payload": {"targets": []}}, cards, content, {}, 4
		),
		"Resolve Operation"
	)
	assert_eq(
		UiActionContext.primary_label(
			{"actor": 0, "type": "resolve_operation", "payload": {"targets": [{"instance_id": 20}]}},
			cards,
			content,
			{},
			4
		),
		"Resolve Operation → Target Unit"
	)
	assert_eq(
		UiActionContext.primary_label({"actor": 0, "type": "decline_operation", "payload": {}}, cards, content, {}, 4),
		"Decline Operation"
	)
	assert_eq(
		UiActionContext.primary_label(
			{"actor": 0, "type": "resolve_trigger", "payload": {"targets": [{"seat": 1}]}}, cards, content, {}, 4
		),
		"Resolve Trigger → P1"
	)
	var fallback := {
		"actor": 0,
		"type": "activate_ability",
		"payload": {"instance_id": 10, "ability_index": 0, "payment": {}},
	}
	assert_eq(UiActionContext.primary_label(fallback, cards, content, {}, 4), "Activate Battle Unit: Strike")


func test_signature_set_and_combat_flags() -> void:
	var a := {"actor": 0, "type": "play_directive", "payload": {"instance_id": 2, "targets": [{"seat": 1}]}}
	var b := {"actor": 0, "type": "play_directive", "payload": {"instance_id": 2, "targets": [{"seat": 1}]}}
	var c := {"actor": 0, "type": "play_directive", "payload": {"instance_id": 2, "targets": [{"instance_id": 20}]}}
	assert_eq(UiActionContext.action_signature(a), UiActionContext.action_signature(b))
	assert_ne(UiActionContext.action_signature(a), UiActionContext.action_signature(c))
	var signatures := UiActionContext.signature_set([a, b, c, "ignored"])
	assert_eq(signatures.size(), 2)
	var view := _view()
	view["pending_decision"] = {
		"type": "combat",
		"step": "blocks",
		"attacker_seat": 1,
		"declarations": [{"instance_id": 10, "target_seat": 0}],
		"blockers": [{"blocker_instance_id": 20, "attacker_instance_id": 10, "defender_seat": 0}],
	}
	var flags := UiActionContext.combat_card_flags(view, {"1": 1}, {"3": 20})
	var targets: Dictionary = flags.get("attack_targets", {})
	assert_eq(int(targets.get("1", -1)), 1)
	assert_eq(int(targets.get("10", -1)), 0)
	var blocking: Dictionary = flags.get("blocking", {})
	assert_true(bool(blocking.get("3", false)))
	assert_true(bool(blocking.get("20", false)))
	assert_false(bool(blocking.get("999", false)))
	var empty_flags := UiActionContext.combat_card_flags(_view(), {}, {})
	assert_eq((empty_flags.get("attack_targets", {"x": 1}) as Dictionary).size(), 0)
	assert_eq((empty_flags.get("blocking", {"x": 1}) as Dictionary).size(), 0)
