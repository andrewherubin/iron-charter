extends "res://tests/framework/test_case.gd"
## UI helpers for the six-phase turn (Post-Combat Development) and simultaneous
## multi-defender block prompts/redaction cues.

const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")


func test_post_combat_phase_bar_labels_and_auto_end() -> void:
	assert_eq(UiPresenter.PHASE_STEPS.size(), 6, "phase bar has six nodes")
	var states := UiPresenter.phase_step_states(GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	assert_eq(states.size(), 6)
	assert_eq(str(states[4].get("name", "")), "Post-Combat")
	assert_eq(str(states[4].get("state", "")), "active")
	assert_eq(str(states[5].get("name", "")), "End")
	assert_eq(str(states[5].get("state", "")), "upcoming")
	assert_eq(UiPresenter.phase_name(GameStateScript.Phase.POST_COMBAT_DEVELOPMENT), "POST-COMBAT DEVELOPMENT")
	assert_eq(UiPresenter.phase_name(GameStateScript.Phase.END), "END")
	assert_eq(UiPresenter.phase_name(GameStateScript.Phase.GAME_OVER), "GAME_OVER")
	assert_true(
		UiPresenter.phase_hint(GameStateScript.Phase.POST_COMBAT_DEVELOPMENT).contains("Post-Combat Development")
	)
	var end_action := {"actor": 0, "type": "end_phase", "payload": {}}
	assert_eq(
		UiActionContext.primary_label(end_action, {}, {}, {}, GameStateScript.Phase.POST_COMBAT_DEVELOPMENT),
		"End Post-Combat Development"
	)
	assert_eq(UiActionContext.primary_label(end_action, {}, {}, {}, GameStateScript.Phase.END), "End Turn")
	var view := {
		"active_seat": 0,
		"viewer_seat": 0,
		"phase": GameStateScript.Phase.POST_COMBAT_DEVELOPMENT,
		"pending_decision": {},
		"pending_decisions": [],
		"game_over": false,
	}
	var concession := {"actor": 0, "type": "concede", "payload": {}}
	var auto := UiActionContext.auto_end_phase_action([end_action, concession], view, 0)
	assert_eq(str(auto.get("type", "")), "end_phase", "post-combat development auto-ends when only end_phase remains")
	var process_action := {"actor": 0, "type": "process_card", "payload": {"instance_id": 1}}
	assert_true(
		UiActionContext.auto_end_phase_action([end_action, process_action, concession], view, 0).is_empty(),
		"auto-end waits while a post-combat development action is available"
	)


func test_help_copy_covers_six_phases_and_simultaneous_declarations() -> void:
	var text := ""
	for raw_section in UiCopy.help_sections():
		for line in (raw_section as Dictionary).get("lines", []):
			text += str(line) + "\n"
	assert_true(text.contains("Start, Draw, Development, Combat, Post-Combat Development, and End"))
	assert_true(text.contains("All attackers are declared together"))
	assert_true(text.contains("blocks simultaneously"))
	assert_true(text.contains("stay hidden until all defenders have submitted"))


func test_combat_status_handles_simultaneous_pending_defenders() -> void:
	var cards := {
		"1": {"instance_id": 1, "name": "Guard"},
		"2": {"instance_id": 2, "name": "Raider"},
	}
	var view := {
		"game_over": false,
		"pending_decision":
		{
			"type": "combat",
			"step": "blocks",
			"attacker_seat": 0,
			"pending_defenders": [1, 2],
			"declarations": [{"instance_id": 2, "target_seat": 2}],
			"block_submissions": {},
		},
	}
	var human_second := CombatUI.combat_status(view, cards, 2, {})
	assert_true(bool(human_second.get("active", false)), "human defender can act even when not first pending defender")
	assert_true(str(human_second.get("text", "")).contains("Confirm Blocks"))
	assert_true(str(human_second.get("text", "")).contains("revealed together"))
	var attacker_status := CombatUI.combat_status(view, cards, 0, {})
	assert_false(bool(attacker_status.get("active", true)))
	assert_true(str(attacker_status.get("text", "")).contains("Opponent is choosing blockers"))
	assert_true(str(attacker_status.get("text", "")).contains("P1, P2"))
	var staged := CombatUI.combat_status(view, cards, 2, {"1": 2})
	assert_true(bool(staged.get("active", false)))
	assert_true(str(staged.get("text", "")).contains("Guard blocks Raider"))
	# View-level deciding helpers treat every pending defender as eligible.
	assert_true(UiActionView.can_seat_act_for_view(view, 1))
	assert_true(UiActionView.can_seat_act_for_view(view, 2))
	assert_false(UiActionView.can_seat_act_for_view(view, 0))
	var resolved_view := {
		"game_over": false,
		"pending_decision":
		{
			"type": "combat",
			"step": "resolve",
			"attacker_seat": 0,
			"pending_defenders": [],
		},
	}
	assert_true(UiActionView.can_seat_act_for_view(resolved_view, 0))
	assert_false(UiActionView.can_seat_act_for_view(resolved_view, 1))
