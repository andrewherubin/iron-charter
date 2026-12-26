extends "res://tests/framework/test_case.gd"

const UiController = preload("res://src/ui/controller.gd")
const RngScript = preload("res://src/core/rng.gd")


func test_ai_candidate_actions_filters_actor_and_prefers_non_concede() -> void:
	var legal := [
		{"actor": 0, "type": "concede", "payload": {}},
		{"actor": 1, "type": "concede", "payload": {}},
		{"actor": 1, "type": "end_phase", "payload": {}},
		{"actor": 0, "type": "declare_attackers", "payload": {"attackers": []}},
		{"actor": 1, "type": "skip_blocks", "payload": {}},
	]
	var for_one: Array = UiController.ai_candidate_actions(legal, 1)
	assert_eq(for_one.size(), 2)
	for action in for_one:
		assert_eq(int((action as Dictionary).get("actor", -1)), 1)
		assert_ne(str((action as Dictionary).get("type", "")), "concede")
	var for_zero: Array = UiController.ai_candidate_actions(legal, 0)
	assert_eq(for_zero.size(), 1)
	assert_eq(str((for_zero[0] as Dictionary).get("type", "")), "declare_attackers")
	assert_eq(UiController.ai_candidate_actions(legal, 7).size(), 0)
	var only_concede := [
		{"actor": 1, "type": "concede", "payload": {}},
		{"actor": 1, "type": "resolve_trigger", "payload": {"targets": []}},
	]
	assert_eq(UiController.ai_candidate_actions(only_concede, 1).size(), 1)
	var just_concede := [{"actor": 1, "type": "concede", "payload": {}}]
	var fallback: Array = UiController.ai_candidate_actions(just_concede, 1)
	assert_eq(fallback.size(), 1)
	assert_eq(str((fallback[0] as Dictionary).get("type", "")), "concede")


func test_fallback_choice_is_deterministic_for_seeded_picker() -> void:
	var candidates := [
		{"actor": 1, "type": "end_phase", "payload": {}},
		{"actor": 1, "type": "process_card", "payload": {}},
		{"actor": 1, "type": "deploy_unit", "payload": {}},
		{"actor": 1, "type": "concede", "payload": {}},
	]
	var first: Dictionary = UiController.fallback_choice(candidates, RngScript.new(42))
	var second: Dictionary = UiController.fallback_choice(candidates, RngScript.new(42))
	assert_eq(first, second)
	assert_ne(str(first.get("type", "")), "")
	var saw_different: bool = false
	var baseline := str(first.get("type", ""))
	for seed_value in range(1, 20):
		var picked: Dictionary = UiController.fallback_choice(candidates, RngScript.new(seed_value))
		assert_eq(int(picked.get("actor", -1)), 1)
		if str(picked.get("type", "")) != baseline:
			saw_different = true
	assert_true(saw_different, "seeded picker should vary across seeds")
	assert_eq(UiController.fallback_choice([], RngScript.new(1)).size(), 0)
	assert_eq(UiController.fallback_choice([{"actor": 1, "type": "end_phase"}], null).get("type", ""), "end_phase")


func test_bot_available_is_boolean() -> void:
	var available: bool = UiController.bot_available()
	assert_true(available == true or available == false)
	assert_eq(str(UiController.AI_BOT_PATH), "res://src/ai/heuristic_bot.gd")
