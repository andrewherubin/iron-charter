extends "res://tests/framework/test_case.gd"

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func test_pending_prompts_cover_new_decision_types() -> void:
	assert_eq(UiPresenter.pending_prompt({"type": "ability_trigger"}), "Prompt: resolve triggered ability")
	assert_eq(UiPresenter.pending_prompt({"type": "operation_trigger"}), "Prompt: resolve triggered operation")
	assert_eq(UiPresenter.pending_prompt({"type": "trigger_order"}), "Prompt: order your triggers")
	assert_eq(UiPresenter.pending_prompt({"type": "combat", "step": "blocks"}), "Prompt: assign blockers or skip")
	assert_eq(UiPresenter.pending_prompt({"type": "combat", "step": "resolve"}), "Prompt: resolve combat")
	assert_eq(UiPresenter.pending_prompt({"type": "combat", "step": "declare_attackers"}), "Prompt: declare attackers")
	assert_eq(UiPresenter.pending_prompt({"type": "mystery", "step": "x"}), "Prompt: mystery x")


func test_prompt_text_reads_engine_pending_and_phase() -> void:
	assert_eq(UiPresenter.prompt_text(null), "")
	var engine = GameEngineScript.new()
	assert_eq(UiPresenter.prompt_text(engine), "Prompt: start match")
	engine.state.pending_decision = {"type": "ability_trigger"}
	assert_eq(UiPresenter.prompt_text(engine), "Prompt: resolve triggered ability")
	engine.state.pending_decision = {"type": "operation_trigger"}
	assert_eq(UiPresenter.prompt_text(engine), "Prompt: resolve triggered operation")
	engine.state.pending_decision = {"type": "trigger_order"}
	assert_eq(UiPresenter.prompt_text(engine), "Prompt: order your triggers")
	engine.state.pending_decision = {"type": "combat", "step": "blocks"}
	assert_eq(UiPresenter.prompt_text(engine), "Prompt: assign blockers or skip")
	engine.state.pending_decision = {}
	engine.state.phase = 4
	assert_eq(UiPresenter.prompt_text(engine), "Prompt: combat")
	engine.state.phase = 3
	assert_eq(UiPresenter.prompt_text(engine), "")


func test_action_categories_and_primary_for_new_types() -> void:
	assert_eq(UiPresenter.action_category("activate_ability"), "ability")
	assert_eq(UiPresenter.action_category("resolve_trigger"), "trigger")
	assert_eq(UiPresenter.action_category("order_triggers"), "trigger")
	assert_true(UiPresenter.is_primary_action("order_triggers"))
	assert_eq(UiPresenter.action_category("resolve_operation"), "operation")
	assert_eq(UiPresenter.action_category("decline_operation"), "operation")
	assert_eq(UiPresenter.action_category("concede"), "end")
	assert_eq(UiPresenter.action_category("unknown_action"), "other")
	assert_true(UiPresenter.is_primary_action("resolve_trigger"))
	assert_true(UiPresenter.is_primary_action("resolve_operation"))
	assert_true(UiPresenter.is_primary_action("decline_operation"))
	assert_true(UiPresenter.is_primary_action("end_phase"))
	assert_false(UiPresenter.is_primary_action("activate_ability"))
	assert_false(UiPresenter.is_primary_action("activate_doctrine"))
	var action_types := [
		"start_match",
		"declare_attackers",
		"assign_blockers",
		"skip_blocks",
		"resolve_combat",
		"process_card",
		"deploy_unit",
		"deploy_leader",
		"deploy_infrastructure",
		"play_directive",
		"set_operation",
		"activate_ability",
		"activate_doctrine",
		"resolve_operation",
		"decline_operation",
		"resolve_trigger",
		"order_triggers",
		"end_phase",
		"concede",
	]
	for t in action_types:
		var cat := UiPresenter.action_category(str(t))
		assert_true(
			UiPresenter.ACTION_CATEGORY_ORDER.has(cat), "category %s for %s must be in category order" % [cat, str(t)]
		)
