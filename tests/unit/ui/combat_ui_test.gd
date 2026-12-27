extends "res://tests/framework/test_case.gd"

const CombatUI = preload("res://src/ui/combat_ui.gd")
const BootScript = preload("res://src/ui/boot.gd")


func test_attacker_targets_scans_all_attackers_in_combined_actions() -> void:
	var declares := [
		{"actor": 0, "type": "declare_attackers", "payload": {"attackers": [{"instance_id": 1, "target_seat": 1}]}},
		{"actor": 0, "type": "declare_attackers", "payload": {"attackers": [{"instance_id": 2, "target_seat": 1}]}},
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload": {"attackers": [{"instance_id": 1, "target_seat": 1}, {"instance_id": 2, "target_seat": 2}]},
		},
		{
			"actor": 0,
			"type": "declare_attackers",
			"payload": {"attackers": [{"instance_id": 3, "target_seat": 1}, {"instance_id": 1, "target_seat": 2}]},
		},
		{"actor": 0, "type": "end_phase", "payload": {}},
	]
	var legal_declares: Array = CombatUI.legal_declare_attack_actions(declares)
	assert_eq(legal_declares.size(), 4)
	var targets: Dictionary = CombatUI.attacker_targets(legal_declares)
	assert_eq(targets.keys().size(), 3)
	assert_eq(targets.get("1", []), [1, 2])
	assert_eq(targets.get("2", []), [1, 2])
	assert_eq(targets.get("3", []), [1])
	assert_eq(CombatUI.first_target_for_attacker(legal_declares, 2), 1)
	assert_eq(CombatUI.first_target_for_attacker(legal_declares, 99), -1)
	assert_eq(CombatUI.attacker_targets([]).size(), 0)


func test_blocker_options_scans_all_assignments_in_combined_actions() -> void:
	var blocks := [
		{
			"actor": 1,
			"type": "assign_blockers",
			"payload": {"assignments": [{"blocker_instance_id": 10, "attacker_instance_id": 1}]},
		},
		{
			"actor": 1,
			"type": "assign_blockers",
			"payload":
			{
				"assignments":
				[
					{"blocker_instance_id": 11, "attacker_instance_id": 1},
					{"blocker_instance_id": 12, "attacker_instance_id": 2},
				],
			},
		},
		{
			"actor": 1,
			"type": "assign_blockers",
			"payload":
			{
				"assignments":
				[
					{"blocker_instance_id": 10, "attacker_instance_id": 2},
					{"blocker_instance_id": 11, "attacker_instance_id": 2},
				],
			},
		},
		{"actor": 1, "type": "skip_blocks", "payload": {}},
	]
	var legal_blocks: Array = CombatUI.legal_assign_block_actions(blocks)
	assert_eq(legal_blocks.size(), 3)
	var options: Dictionary = CombatUI.blocker_options(legal_blocks)
	assert_eq(options.keys().size(), 3)
	assert_eq(options.get("10", []), [1, 2])
	assert_eq(options.get("11", []), [1, 2])
	assert_eq(options.get("12", []), [2])
	assert_eq(CombatUI.first_attacker_for_blocker(legal_blocks, 12), 2)
	assert_eq(CombatUI.first_attacker_for_blocker(legal_blocks, 99), -1)
	assert_eq(CombatUI.blocker_options([]).size(), 0)


func test_combat_staging_helpers_merge_reassign_and_remove() -> void:
	var attack_one := {
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 1, "target_seat": 1}]},
	}
	var attack_two := {
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 2, "target_seat": 2}]},
	}
	var attack_multi := {
		"actor": 0,
		"type": "declare_attackers",
		"payload":
		{
			"attackers":
			[
				{"instance_id": 1, "target_seat": 2},
				{"instance_id": 3, "target_seat": 1},
			],
		},
	}
	assert_eq(CombatUI.combat_action_kind(attack_one), "attack")
	assert_eq(CombatUI.combat_action_kind({"type": "skip_blocks", "payload": {}}), "")
	assert_eq(CombatUI.combat_action_kind({"type": "resolve_combat", "payload": {}}), "")
	var attacks: Dictionary = CombatUI.merge_attack_selection({}, attack_one)
	assert_eq(attacks, {"1": 1})
	attacks = CombatUI.merge_attack_selection(attacks, attack_two)
	assert_eq(attacks, {"1": 1, "2": 2})
	attacks = CombatUI.merge_attack_selection(attacks, attack_multi)
	assert_eq(attacks, {"1": 2, "2": 2, "3": 1}, "reassignment updates the target without duplicating")
	assert_true(attacks.has("1"))
	assert_eq(CombatUI.remove_staged_instance(attacks, 1), {"2": 2, "3": 1}, "removing a staged attacker works")
	var block_one := {
		"actor": 1,
		"type": "assign_blockers",
		"payload": {"assignments": [{"blocker_instance_id": 10, "attacker_instance_id": 1}]},
	}
	var block_two := {
		"actor": 1,
		"type": "assign_blockers",
		"payload":
		{
			"assignments":
			[
				{"blocker_instance_id": 11, "attacker_instance_id": 1},
				{"blocker_instance_id": 12, "attacker_instance_id": 2},
			],
		},
	}
	assert_eq(CombatUI.combat_action_kind(block_one), "block")
	var blocks: Dictionary = CombatUI.merge_block_selection({}, block_one)
	assert_eq(blocks, {"10": 1})
	blocks = CombatUI.merge_block_selection(blocks, block_two)
	assert_eq(blocks, {"10": 1, "11": 1, "12": 2})
	blocks = (
		CombatUI
		. merge_block_selection(
			blocks,
			{
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": 10, "attacker_instance_id": 2}]},
			},
		)
	)
	assert_eq(blocks["10"], 2, "reassigning a blocker updates its target")
	assert_eq(CombatUI.remove_staged_instance(blocks, 11), {"10": 2, "12": 2})
	assert_eq(
		CombatUI.merge_block_selection(blocks, {"type": "skip_blocks", "payload": {}}),
		blocks,
		"non-combat actions do not modify staged selections"
	)


func test_boot_click_and_menu_combat_actions_stage_instead_of_submitting() -> void:
	var boot = BootScript.new()
	boot._engine = RefCounted.new()
	var block_action := {
		"actor": 0,
		"type": "assign_blockers",
		"payload": {"assignments": [{"blocker_instance_id": 10, "attacker_instance_id": 1}]},
	}
	boot._submit_human_action(block_action)
	assert_eq(boot._block_selection, {"10": 1}, "clicked block action must stage, not submit")
	assert_eq(boot._attack_selection, {})
	var second_block := {
		"actor": 0,
		"type": "assign_blockers",
		"payload": {"assignments": [{"blocker_instance_id": 11, "attacker_instance_id": 2}]},
	}
	boot._submit_human_action(second_block)
	assert_eq(boot._block_selection, {"10": 1, "11": 2}, "additional block clicks accumulate in staging")
	var attack_action := {
		"actor": 0,
		"type": "declare_attackers",
		"payload": {"attackers": [{"instance_id": 20, "target_seat": 1}]},
	}
	boot._submit_human_action(attack_action)
	assert_eq(boot._attack_selection, {"20": 1}, "clicked attack action must stage, not submit")
	# Clicking an already-staged card again removes it from staging.
	assert_true(boot._remove_staged_combat_card(11))
	assert_eq(boot._block_selection, {"10": 1})
	assert_true(boot._remove_staged_combat_card(10))
	assert_eq(boot._block_selection, {})
	assert_false(boot._remove_staged_combat_card(10))
	assert_true(boot._remove_staged_combat_card(20))
	assert_eq(boot._attack_selection, {})
	boot.free()
