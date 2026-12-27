extends "res://tests/framework/test_case.gd"

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiPileStack = preload("res://src/ui/pile_stack.gd")


func test_phase_step_states_mark_done_active_and_upcoming() -> void:
	var states := UiPresenter.phase_step_states(3)
	assert_eq(states.size(), 5)
	var names: Array = []
	var step_states: Array = []
	for step in states:
		names.append(str(step.get("name", "")))
		step_states.append(str(step.get("state", "")))
	assert_eq(names, ["Start", "Draw", "Development", "Combat", "End"])
	assert_eq(step_states, ["done", "done", "active", "upcoming", "upcoming"])
	var setup_states := UiPresenter.phase_step_states(0)
	for step in setup_states:
		assert_eq(str(step.get("state", "")), "upcoming")
	var game_over_states := UiPresenter.phase_step_states(6)
	for step in game_over_states:
		assert_eq(str(step.get("state", "")), "done")
	var start_states := UiPresenter.phase_step_states(1)
	assert_eq(str(start_states[0].get("state", "")), "active")
	assert_eq(str(start_states[1].get("state", "")), "upcoming")


func test_category_titles_cover_all_action_categories() -> void:
	assert_eq(UiPresenter.category_title("combat"), "Combat")
	assert_eq(UiPresenter.category_title("play"), "Play Cards")
	assert_eq(UiPresenter.category_title("ability"), "Abilities")
	assert_eq(UiPresenter.category_title("process"), "Process")
	assert_eq(UiPresenter.category_title("doctrine"), "Doctrine")
	assert_eq(UiPresenter.category_title("operation"), "Operations")
	assert_eq(UiPresenter.category_title("trigger"), "Triggers")
	assert_eq(UiPresenter.category_title("start"), "Match")
	assert_eq(UiPresenter.category_title("end"), "Turn")
	assert_eq(UiPresenter.category_title("other"), "Other")
	assert_eq(UiPresenter.category_title("mystery"), "Mystery")


func test_combat_summaries_for_staged_and_pending_combat() -> void:
	var cards := {
		"1": {"instance_id": 1, "name": "Forge Unit"},
		"2": {"instance_id": 2, "name": "Guard"},
		"20": {"instance_id": 20, "name": "Enemy Unit"},
	}
	assert_eq(CombatUI.attack_summary({}, cards), "")
	assert_eq(CombatUI.attack_summary({"2": 1, "1": 1}, cards), "Attackers: Forge Unit → P1, Guard → P1")
	assert_eq(CombatUI.block_summary({}, cards), "")
	assert_eq(CombatUI.block_summary({"20": 1}, cards), "Blocks: Enemy Unit blocks Forge Unit")
	var view := {
		"active_seat": 1,
		"pending_decision":
		{
			"type": "combat",
			"step": "blocks",
			"attacker_seat": 1,
			"declarations": [{"instance_id": 20, "target_seat": 0}],
			"blockers": [],
			"pending_defenders": [0],
		},
		"players":
		[
			{"seat": 0, "name": "You", "zones": {"battlefield": {"cards": []}}},
			{
				"seat": 1,
				"name": "AI",
				"zones":
				{
					"battlefield":
					{
						"cards":
						[
							{
								"instance_id": 20,
								"name": "Enemy Unit",
								"kind": "unit",
								"factions": ["military"],
								"zone": "battlefield",
							},
						]
					}
				},
			},
		],
	}
	var pending_text := CombatUI.combat_summary(view, cards, 0, {}, {})
	assert_true(pending_text.contains("Combat step: blocks"))
	assert_true(pending_text.contains("Enemy Unit -> P0"))
	assert_true(pending_text.contains("unblocked"))
	assert_true(pending_text.contains("Defenders to act: P0"))
	var empty_view := {"pending_decision": {}}
	assert_eq(CombatUI.combat_summary(empty_view, cards, 0, {}, {}), "")
	assert_eq(CombatUI.combat_summary(empty_view, cards, 0, {"1": 1}, {}), "Staged — Attackers: Forge Unit → P1")
	assert_eq(CombatUI.combat_summary(empty_view, cards, 0, {}, {"2": 1}), "Staged — Blocks: Guard blocks Forge Unit")


func test_parse_seed_validation_errors() -> void:
	assert_eq(UiSetupView.parse_seed("1"), {"ok": true, "seed": 1, "error": ""})
	assert_eq(UiSetupView.parse_seed("  42 "), {"ok": true, "seed": 42, "error": ""})
	assert_eq(UiSetupView.parse_seed("0"), {"ok": true, "seed": 0, "error": ""})
	assert_eq(UiSetupView.parse_seed("2147483647"), {"ok": true, "seed": 2147483647, "error": ""})
	var empty := UiSetupView.parse_seed("  ")
	assert_false(bool(empty.get("ok", true)))
	assert_true(str(empty.get("error", "")).contains("Enter a seed"))
	var alpha := UiSetupView.parse_seed("12abc")
	assert_false(bool(alpha.get("ok", true)))
	assert_true(str(alpha.get("error", "")).contains("whole number"))
	var negative := UiSetupView.parse_seed("-5")
	assert_false(bool(negative.get("ok", true)))
	assert_true(str(negative.get("error", "")).contains("between 0 and 2147483647"))
	var too_big := UiSetupView.parse_seed("2147483648")
	assert_false(bool(too_big.get("ok", true)))
	assert_true(str(too_big.get("error", "")).contains("between 0 and 2147483647"))


func test_leader_and_doctrine_previews_include_stats_rules_and_flavor() -> void:
	assert_eq(UiSetupView.leader_preview({}), "")
	assert_eq(UiSetupView.doctrine_preview({}), "")
	var leader := {
		"stats": {"power": 2, "toughness": 3},
		"cost": {"generic": 2, "pips": {"industry": 1}},
		"rules_text": "Other friendly units get +1 power.",
		"flavor_text": "The line moves.",
		"abilities": [{"name": "Oversee"}],
	}
	var leader_text := UiSetupView.leader_preview(leader)
	assert_true(leader_text.contains("P/T 2/3"))
	assert_true(leader_text.contains("Cost: 2 generic + 1 Industry"))
	assert_true(leader_text.contains("Other friendly units get +1 power."))
	assert_true(leader_text.contains("The line moves."))
	var float_stats_leader := {
		"stats": {"power": 2.0, "toughness": 3.0},
		"cost": {"generic": 2.0, "pips": {"industry": 1.0}},
		"rules_text": "Float stats.",
	}
	var float_text := UiSetupView.leader_preview(float_stats_leader)
	assert_true(float_text.contains("P/T 2/3"), "JSON floats must render as whole stats: %s" % float_text)
	assert_false(float_text.contains("2.0/3.0"))
	assert_true(float_text.contains("Cost: 2 generic + 1 Industry"))
	var ability_only := UiSetupView.leader_preview({"rules_text": "", "abilities": [{"name": "Oversee"}]})
	assert_eq(ability_only, "Oversee")
	assert_eq(UiSetupView.leader_preview({"rules_text": "Bare"}), "Bare")
	var doctrine := {
		"rules_text": "Start with 1 additional Industry capacity.",
		"persistent_effect": {"description": "Gain 1 Industry capacity."},
		"activated_ability": {"name": "Run the Line"},
		"flavor_text": "Output is a habit.",
	}
	var doctrine_text := UiSetupView.doctrine_preview(doctrine)
	assert_true(doctrine_text.contains("Start with 1 additional Industry capacity."))
	assert_true(doctrine_text.contains("Passive: Gain 1 Industry capacity."))
	assert_true(doctrine_text.contains("Activate: Run the Line"))
	assert_true(doctrine_text.contains("Output is a habit."))
	var rules_only := UiSetupView.doctrine_preview(
		{"rules_text": "Draw.", "persistent_effect": {}, "activated_ability": {}}
	)
	assert_eq(rules_only, "Draw.")


func test_deciding_seat_helpers_for_pending_and_view() -> void:
	assert_eq(UiActionView.deciding_seat_for_pending({}, 2), 2)
	assert_eq(UiActionView.deciding_seat_for_pending({"type": "operation_trigger", "seat": 0}, 1), 0)
	assert_eq(UiActionView.deciding_seat_for_pending({"type": "ability_trigger", "seat": 1}, 0), 1)
	assert_eq(
		UiActionView.deciding_seat_for_pending(
			{"type": "combat", "step": "blocks", "attacker_seat": 0, "pending_defenders": [1]}, 0
		),
		1
	)
	assert_eq(
		UiActionView.deciding_seat_for_pending(
			{"type": "combat", "step": "resolve", "attacker_seat": 0, "pending_defenders": []}, 1
		),
		0
	)
	assert_eq(UiActionView.deciding_seat_for_view({}), -1)
	assert_eq(UiActionView.deciding_seat_for_view({"active_seat": 1, "pending_decision": {}}), 1)
	assert_eq(
		UiActionView.deciding_seat_for_view(
			{"active_seat": 1, "pending_decision": {"type": "operation_trigger", "seat": 0}}
		),
		0
	)


func test_combat_status_prompts_cover_blocks_and_resolve() -> void:
	var cards := {
		"1": {"instance_id": 1, "name": "Guard"},
		"2": {"instance_id": 2, "name": "Raider"},
	}
	var blocks_view := {
		"game_over": false,
		"pending_decision":
		{
			"type": "combat",
			"step": "blocks",
			"attacker_seat": 1,
			"pending_defenders": [0],
		},
	}
	var defend_prompt := CombatUI.combat_status(blocks_view, cards, 0, {})
	assert_true(bool(defend_prompt.get("active", false)))
	assert_true(str(defend_prompt.get("text", "")).contains("Drag a ready unit onto an attacker"))
	assert_true(str(defend_prompt.get("text", "")).contains("Skip Blocks"))
	var staged_block := CombatUI.combat_status(blocks_view, cards, 0, {"1": 2})
	assert_true(bool(staged_block.get("active", false)))
	assert_true(str(staged_block.get("text", "")).contains("Guard blocks Raider"))
	assert_true(str(staged_block.get("text", "")).contains("Assign Blocks"))
	var attacker_wait := CombatUI.combat_status(blocks_view, cards, 1, {})
	assert_false(bool(attacker_wait.get("active", true)))
	assert_true(str(attacker_wait.get("text", "")).contains("Opponent is choosing blockers"))
	var resolve_view := {
		"game_over": false,
		"pending_decision":
		{
			"type": "combat",
			"step": "resolve",
			"attacker_seat": 0,
			"pending_defenders": [],
		},
	}
	var resolve_prompt := CombatUI.combat_status(resolve_view, cards, 0, {})
	assert_true(bool(resolve_prompt.get("active", false)))
	assert_true(str(resolve_prompt.get("text", "")).contains("Resolve Combat"))
	var waiting_resolve := CombatUI.combat_status(resolve_view, cards, 1, {})
	assert_false(bool(waiting_resolve.get("active", true)))
	assert_true(str(waiting_resolve.get("text", "")).contains("Waiting for combat"))
	assert_true(CombatUI.combat_status({"game_over": false, "pending_decision": {}}, cards, 0, {}).is_empty())
	assert_true(
		CombatUI.combat_status({"game_over": true, "pending_decision": {"type": "combat"}}, cards, 0, {}).is_empty()
	)


func test_ui_presenter_friendly_cost_confirm_and_help_helpers() -> void:
	assert_eq(UiPresenter.friendly_cost({}), "")
	assert_eq(
		UiPresenter.friendly_cost({"generic": 2, "pips": {"industry": 1, "military": 2}}),
		"2 generic + 1 Industry + 2 Military"
	)
	assert_eq(UiPresenter.friendly_cost({"generic": 0, "pips": {"commerce": 1}}), "1 Commerce")
	assert_true(UiCopy.confirm_prompt("").is_empty())
	assert_true(UiCopy.confirm_prompt("open_actions").is_empty())
	var concede := UiCopy.confirm_prompt("concede")
	assert_eq(str(concede.get("title", "")), "CONCEDE MATCH")
	assert_true(str(concede.get("message", "")).contains("ends immediately"))
	assert_true(bool(concede.get("danger", false)))
	var quit := UiCopy.confirm_prompt("quit")
	assert_eq(str(quit.get("title", "")), "QUIT IRON CHARTER")
	assert_true(str(quit.get("message", "")).contains("lost"))
	assert_true(
		UiCopy.modal_body_min_height("confirm") >= 120.0, "confirmation modal must keep room for its action buttons"
	)
	assert_eq(UiCopy.modal_body_min_height("help"), 300.0)
	assert_eq(UiCopy.modal_body_min_height("pile"), 210.0)
	var sections := UiCopy.help_sections()
	assert_true(sections.size() >= 5)
	var combined := ""
	for raw_section in sections:
		var section: Dictionary = raw_section
		assert_true(str(section.get("title", "")) != "")
		for raw_line in section.get("lines", []):
			combined += str(raw_line) + "\n"
	assert_true(combined.contains("Drag cards"))
	assert_true(combined.contains("Click a card or Doctrine to act"))
	assert_true(combined.contains("single available action"))
	assert_true(combined.contains("Only Unit cards"))
	assert_true(combined.contains("LIFE bar"))
	assert_true(combined.contains("Esc"))
	assert_true(combined.contains("ask for confirmation"))
	assert_eq(UiCopy.modal_body_min_height("info"), 210.0)
	assert_eq(UiCopy.inspect_note({}, 0), "")
	assert_eq(UiCopy.inspect_note({"game_over": true, "active_seat": 0}, 0), "Match complete.")
	assert_true(
		UiCopy.inspect_note({"game_over": false, "active_seat": 0, "pending_decision": {"type": "combat"}}, 0).contains(
			"decision prompt"
		)
	)
	assert_eq(
		UiCopy.inspect_note({"game_over": false, "active_seat": 1, "pending_decision": {}}, 0), "Wait for your turn."
	)
	assert_true(
		UiCopy.inspect_note({"game_over": false, "active_seat": 0, "pending_decision": {}}, 0).contains(
			"No legal actions"
		)
	)


func test_pile_stack_and_presenter_pile_helpers() -> void:
	assert_eq(UiCopy.pile_title("graveyard"), "GRAVEYARD")
	assert_eq(UiCopy.pile_title("processing_zone"), "PROCESSED")
	assert_eq(UiCopy.pile_title("deck"), "DECK")
	assert_eq(UiCopy.pile_title("hand"), "HAND")
	assert_true(UiCopy.pile_description("graveyard").contains("Destroyed"))
	assert_true(UiCopy.pile_description("processing_zone").contains("Face-up Unit"))
	assert_true(UiCopy.pile_description("deck").contains("hidden"))
	var stack := UiPileStack.new()
	assert_eq(stack.custom_minimum_size, Vector2(32, 38))
	stack.configure(3, true, UiTheme.AMBER)
	assert_eq(stack.count, 3)
	assert_true(stack.face_up)
	assert_eq(stack.accent, UiTheme.AMBER)
	stack.configure(-2, false, UiTheme.TEAL)
	assert_eq(stack.count, 0)
	assert_false(stack.face_up)
	assert_eq(stack.accent, UiTheme.TEAL)
	stack.free()


func test_theme_constructs_variations_and_widgets_configure() -> void:
	var theme := UiTheme.make_theme()
	assert_true(theme != null)
	assert_eq(theme.default_font_size, 14)
	assert_true(theme.has_stylebox("normal", "PrimaryButton"))
	assert_true(theme.get_stylebox("normal", "PrimaryButton") is StyleBoxFlat)
	assert_eq(theme.get_color("font_color", "PrimaryButton"), UiTheme.INK)
	assert_true(theme.has_stylebox("panel", "ActionPanel"))
	assert_true(theme.has_stylebox("panel", "SeatPanel"))
	assert_true(theme.has_stylebox("panel", "GameOverPanel"))
	assert_true(theme.has_stylebox("normal", "OptionButton"))
	assert_true(theme.has_stylebox("normal", "LineEdit"))
	assert_true(theme.has_color("font_color", "Label"))
	var label_node := UiTheme.label("Hello", 18, UiTheme.AMBER)
	assert_eq(label_node.text, "Hello")
	assert_true(label_node.has_theme_font_size_override("font_size"))
	assert_true(label_node.has_theme_color_override("font_color"))
	label_node.free()
	var wrapped := UiTheme.wrap_label("Wrapped", 12, UiTheme.TEXT_MUTED)
	assert_eq(wrapped.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)
	wrapped.free()
	var button := UiTheme.button("End Turn", "PrimaryButton")
	assert_eq(button.text, "End Turn")
	assert_eq(str(button.theme_type_variation), "PrimaryButton")
	button.free()
	var panel := UiTheme.panel("BarPanel")
	assert_eq(str(panel.theme_type_variation), "BarPanel")
	panel.free()
	var divider := UiTheme.divider()
	assert_eq(divider.color, UiTheme.BORDER_SOFT)
	assert_eq(divider.custom_minimum_size, Vector2(0, 1))
	divider.free()
	var widget := UiCardWidget.new()
	(
		widget
		. configure(
			{
				"instance_id": 7,
				"name": "Test Unit",
				"kind": "unit",
				"factions": ["industry"],
				"cost": {"generic": 1, "pips": {"industry": 1}},
				"power": 2,
				"toughness": 2,
				"damage": 0,
			},
			{"rules_text": "Test rules."},
			7,
			UiCardWidget.Mode.HAND,
			{"selected": true, "playable": true}
		)
	)
	assert_eq(widget.instance_id, 7)
	assert_eq(widget.custom_minimum_size, Vector2(78, 92))
	assert_true(widget.selected)
	assert_true(widget.playable)
	widget.configure({}, {}, -1, UiCardWidget.Mode.COMMAND, {"drag_payload": {"x": 1}})
	assert_eq(widget.custom_minimum_size, Vector2(78, 92))
	assert_eq(widget.drag_payload.get("x", 0), 1)
	widget.configure({}, {}, -1, UiCardWidget.Mode.PILE, {"scale": 1.0})
	assert_eq(widget.custom_minimum_size, Vector2(40, 48))
	assert_eq(widget.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_false(widget.clickable)
	widget.configure({}, {}, -1, UiCardWidget.Mode.ZOOM, {"hidden": true, "scale": 1.5})
	assert_eq(widget.custom_minimum_size, Vector2(450, 630))
	assert_eq(widget.ui_scale, 1.5)
	assert_true(widget.face_hidden)
	assert_eq(widget.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	widget.free()
