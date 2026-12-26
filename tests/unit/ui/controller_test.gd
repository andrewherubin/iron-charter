extends "res://tests/framework/test_case.gd"

const UiController = preload("res://src/ui/controller.gd")
const RngScript = preload("res://src/core/rng.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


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


func test_choose_ai_action_uses_heuristic_bot_when_available() -> void:
	assert_true(UiController.bot_available(), "heuristic bot script should be present")
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var deck1 = ContentDBScript.load_starter_deck("industry")
	var deck2 = ContentDBScript.load_starter_deck("military")
	var built: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": deck1}, {"name": "P2", "deck_def": deck2}], content, {"seed": 3}
	)
	assert_true(built.get("ok", false))
	var engine = GameEngineScript.create_match(built["config"])
	assert_true(
		(
			engine
			. submit_action({"action_id": 1, "actor": engine.state.active_seat, "type": "start_match", "payload": {}})
			. get("ok", false)
		)
	)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var candidates: Array = UiController.ai_candidate_actions(legal, 0)
	assert_true(candidates.size() > 0)
	var picked: Dictionary = UiController.choose_ai_action(engine.get_player_view(0), candidates, 0, RngScript.new(1))
	assert_false(picked.is_empty(), "heuristic bot should choose an action")
	assert_eq(int(picked.get("actor", -1)), 0)
	assert_ne(str(picked.get("type", "")), "concede")
	assert_true(candidates.has(picked), "picked action must be one of the offered candidates")
