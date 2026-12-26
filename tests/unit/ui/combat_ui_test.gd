extends "res://tests/framework/test_case.gd"

const CombatUI = preload("res://src/ui/combat_ui.gd")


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
