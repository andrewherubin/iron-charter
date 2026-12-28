extends "res://tests/framework/test_case.gd"
## RESET-17C combat preview helpers (effective power, lethal, Breakthrough).

const CombatUI = preload("res://src/ui/combat_ui.gd")


func _pending() -> Dictionary:
	return {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 900, "target_seat": 1}],
		"blockers":
		[
			{"blocker_instance_id": 901, "attacker_instance_id": 900, "defender_seat": 1},
			{"blocker_instance_id": 902, "attacker_instance_id": 900, "defender_seat": 1},
		],
		"pending_defenders": [],
	}


func _cards() -> Dictionary:
	return {
		"900":
		{
			"instance_id": 900,
			"name": "Siege Engine",
			"power": 8,
			"toughness": 5,
			"keywords": [{"id": "breakthrough", "params": {"n": 2}}],
		},
		"901": {"instance_id": 901, "name": "Guard A", "power": 1, "toughness": 2, "damage": 0},
		"902": {"instance_id": 902, "name": "Guard B", "power": 1, "toughness": 3, "damage": 1},
	}


func test_combat_preview_shows_effective_power_lethal_and_breakthrough() -> void:
	var pending := _pending()
	var cards := _cards()
	var previews := CombatUI.combat_preview(pending, cards, {"900": [901, 902]})
	assert_true(previews.has("900"))
	var preview: Dictionary = previews["900"]
	assert_eq(int(preview.get("attacker_power", -1)), 8, "effective power shown")
	assert_eq(int(preview.get("breakthrough", -1)), 2, "breakthrough cap shown")
	# Lethal: Guard A 2, Guard B toughness 3 - 1 marked = 2 -> L=4; X=4; player gets min(2,4)=2; last gets +2.
	assert_eq(int(preview.get("total_lethal", -1)), 4)
	assert_eq(int(preview.get("excess", -1)), 4)
	assert_eq(int(preview.get("player_damage", -1)), 2)
	assert_eq(int(preview.get("excess_to_last_blocker", -1)), 2)
	assert_eq(int(preview.get("total_assigned", -1)), 8)
	var assignments: Array = preview.get("blockers", [])
	assert_eq(assignments.size(), 2)
	assert_eq(int((assignments[0] as Dictionary).get("assigned", -1)), 2)
	assert_eq(int((assignments[1] as Dictionary).get("assigned", -1)), 4)
	var lines := CombatUI._combat_preview_lines(pending, cards, {"900": [901, 902]})
	assert_eq(lines.size(), 1)
	var line := str(lines[0])
	assert_true(line.contains("Siege Engine 8 power"))
	assert_true(line.contains("Guard A takes 2 (lethal 2)"))
	assert_true(line.contains("Guard B takes 4 (lethal 2)"))
	assert_true(line.contains("Breakthrough 2"))
	assert_true(line.contains("P1 takes 2"))
	# Order is respected in preview.
	var reversed := CombatUI.combat_preview(pending, cards, {"900": [902, 901]})
	var reversed_preview: Dictionary = reversed["900"]
	assert_eq(int((reversed_preview.get("blockers", [])[0] as Dictionary).get("assigned", -1)), 2)
	assert_eq(int((reversed_preview.get("blockers", [])[1] as Dictionary).get("assigned", -1)), 4)
	var view := {"game_over": false, "pending_decision": pending}
	var status := CombatUI.combat_status(view, cards, 0, {})
	assert_true(str(status.get("text", "")).contains("Resolve Combat"))
	assert_true(str(status.get("text", "")).contains("Breakthrough 2"))
	var summary := CombatUI.combat_summary(view, cards, 0, {}, {})
	assert_true(summary.contains("Combat step: resolve"))
	assert_true(summary.contains("Siege Engine 8 power"))


func test_combat_preview_handles_unblocked_attacker_and_vigil_reduction_in_power() -> void:
	var pending := {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 900, "target_seat": 1}],
		"blockers": [],
		"pending_defenders": [],
	}
	var cards := {
		"900":
		{
			"instance_id": 900,
			"name": "Siege Engine",
			"power": 4,
			"toughness": 4,
			"keywords": [{"id": "breakthrough", "params": {"n": 2}}],
		}
	}
	var preview: Dictionary = CombatUI.combat_preview(pending, cards)["900"]
	assert_false(bool(preview.get("blocked", true)))
	assert_eq(
		int(preview.get("player_damage", -1)), 4, "unblocked attacker deals full power, Breakthrough does nothing extra"
	)
	assert_eq(int(preview.get("breakthrough", -1)), 2)
	# Reduced power (e.g., Vigil modifier already applied) is used as effective power.
	cards["900"]["power"] = 2
	var reduced: Dictionary = CombatUI.combat_preview(pending, cards)["900"]
	assert_eq(int(reduced.get("attacker_power", -1)), 2)
	assert_eq(int(reduced.get("player_damage", -1)), 2)


func test_combat_preview_and_badges_surface_new_capability_flags() -> void:
	var pending := {
		"type": "combat",
		"step": "blocks",
		"attacker_seat": 0,
		"declarations":
		[
			{"instance_id": 910, "target_seat": 1},
			{"instance_id": 911, "target_seat": 1},
		],
		"blockers": [],
		"pending_defenders": [1],
	}
	var cards := {
		"910":
		{
			"instance_id": 910,
			"name": "Ghost Raider",
			"power": 3,
			"toughness": 2,
			"capability_flags": ["cannot_be_blocked"],
		},
		"911":
		{
			"instance_id": 911,
			"name": "Iron Vanguard",
			"power": 2,
			"toughness": 4,
			"capability_flags": ["must_be_blocked"],
		},
	}
	var previews := CombatUI.combat_preview(pending, cards)
	assert_true(bool(previews["910"].get("attacker_cannot_be_blocked", false)))
	assert_false(bool(previews["910"].get("attacker_must_be_blocked", true)))
	assert_true(bool(previews["911"].get("attacker_must_be_blocked", false)))
	assert_false(bool(previews["911"].get("attacker_cannot_be_blocked", true)))
	var lines := CombatUI._combat_preview_lines(pending, cards)
	assert_eq(lines.size(), 2)
	assert_true(str(lines[0]).contains("(cannot be blocked)"), "preview marks evasion: %s" % str(lines[0]))
	assert_true(str(lines[1]).contains("(must be blocked if able)"), "preview marks taunt: %s" % str(lines[1]))
	var view := {"game_over": false, "pending_decision": pending}
	var status := CombatUI.combat_status(view, cards, 1, {})
	assert_true(
		str(status.get("text", "")).contains("Must block Iron Vanguard"),
		"block step prompts mandatory block: %s" % str(status.get("text", "")),
	)
	var markers := UiCardPresentation.status_badges(cards["910"])
	var kinds: Array = []
	for raw_marker in markers:
		if raw_marker is Dictionary:
			kinds.append(str((raw_marker as Dictionary).get("kind", "")))
	assert_true(kinds.has("cannot_be_blocked"), "card badges include cannot_be_blocked: %s" % str(kinds))
	var markers2 := UiCardPresentation.status_badges(cards["911"])
	var kinds2: Array = []
	for raw_marker2 in markers2:
		if raw_marker2 is Dictionary:
			kinds2.append(str((raw_marker2 as Dictionary).get("kind", "")))
	assert_true(kinds2.has("must_be_blocked"), "card badges include must_be_blocked: %s" % str(kinds2))
	assert_eq(UiCardPresentation.FLAG_LABELS.get("cannot_be_blocked", ""), "Cannot be blocked")
	assert_eq(UiCardPresentation.FLAG_LABELS.get("must_be_blocked", ""), "Must be blocked")
