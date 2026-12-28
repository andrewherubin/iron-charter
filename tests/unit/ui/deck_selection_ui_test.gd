extends "res://tests/framework/test_case.gd"
## UI-only coverage for the own-deck hidden_zone_search decision modal:
## labels/instructions/option lines/answer summaries and opponent fail-closed.

const UiDecisionModal = preload("res://src/ui/decision_modal.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")


func _view_with_decision(decision: Dictionary, seat: int = 0) -> Dictionary:
	var p0 := {
		"seat": 0,
		"name": "You",
		"life": 24,
		"status": 0,
		"zones": {"hand": {"count": 0, "cards": []}, "battlefield": {"count": 0, "cards": []}},
	}
	var p1 := p0.duplicate(true)
	p1["seat"] = 1
	p1["name"] = "Opponent"
	return {
		"viewer_seat": seat,
		"active_seat": 0,
		"phase": 3,
		"pending_decision": {},
		"pending_decisions": [decision],
		"you": p0 if seat == 0 else p1,
		"players": [p0, p1],
		"game_over": false,
	}


func _owner_decision(mode: String) -> Dictionary:
	return {
		"decision_id": 33,
		"kind": "hidden_zone_search",
		"seat": 0,
		"prompt": "Look at the top 4 cards of your deck",
		"context": {"mode": mode, "look_count": 4, "take": 2},
		"options":
		[
			{
				"option_id": "card_5",
				"instance_id": 5,
				"card_id": "deck_unit_a",
				"name": "Deck Unit A",
				"label": "Deck Unit A",
				"zone": "deck",
				"kind": "unit",
			},
			{
				"option_id": "card_6",
				"instance_id": 6,
				"card_id": "deck_infra_b",
				"name": "Deck Infra B",
				"label": "Deck Infra B",
				"zone": "deck",
				"kind": "infrastructure",
			},
		],
		"min": 1,
		"max": 2,
		"optional": true,
		"legal_responses":
		[
			{"instance_ids": []},
			{"instance_ids": [5]},
			{"instance_ids": [6]},
			{"instance_ids": [5, 6]},
		],
	}


func test_owner_modal_shows_private_deck_options_and_answers() -> void:
	var decision := _owner_decision("look_top_select")
	var view := _view_with_decision(decision, 0)
	var model: Dictionary = UiDecisionModal.modal_model(view, 0)
	assert_true(bool(model.get("visible", false)))
	assert_true(bool(model.get("owner", false)))
	assert_eq(str(model.get("kind_label", "")), "Deck Selection")
	assert_true(str(model.get("instructions", "")).contains("top of your deck"))
	assert_eq((model.get("options", []) as Array).size(), 2)
	assert_eq(str((model.get("options", [])[0] as Dictionary).get("label", "")), "Deck Unit A")
	assert_eq(str((model.get("options", [])[0] as Dictionary).get("zone_label", "")), "deck")
	assert_eq((model.get("entries", []) as Array).size(), 4)
	var summaries: Array = []
	for raw_entry in model.get("entries", []):
		var entry: Dictionary = raw_entry
		var action: Dictionary = entry.get("action", {})
		assert_eq(str(action.get("type", "")), "answer_decision")
		var payload: Dictionary = action.get("payload", {})
		assert_eq(str(payload.get("decision_kind", "")), "hidden_zone_search")
		summaries.append(str(entry.get("label", "")))
	assert_true(summaries.has("Decline"))
	assert_true(summaries.has("Deck Unit A"))
	assert_true(summaries.has("Deck Unit A, Deck Infra B"))
	var search_model: Dictionary = UiDecisionModal.modal_model(
		_view_with_decision(_owner_decision("search_deck"), 0), 0
	)
	assert_true(str(search_model.get("instructions", "")).contains("reveal"))
	assert_eq(UiPresenter.decision_kind_label("hidden_zone_search"), "Deck Selection")


func test_opponent_sees_only_neutral_marker_and_never_private_options() -> void:
	var decision := _owner_decision("search_deck")
	var owner_view := _view_with_decision(decision, 0)
	var opponent_marker := {
		"decision_id": 33,
		"kind": "hidden_zone_search",
		"seat": 0,
	}
	var opponent_view := _view_with_decision(opponent_marker, 1)
	var model: Dictionary = UiDecisionModal.modal_model(opponent_view, 1)
	assert_true(bool(model.get("visible", false)))
	assert_true(bool(model.get("neutral", false)))
	assert_false(bool(model.get("owner", true)))
	assert_eq(str(model.get("title", "")), "OPPONENT DECIDING")
	assert_true((model.get("entries", []) as Array).is_empty())
	var notice: Dictionary = UiDecisionModal.opponent_notice(opponent_view, 1)
	assert_true(bool(notice.get("neutral", false)))
	var opponent_serialized := JSON.stringify(opponent_view)
	for secret in ["Deck Unit A", "Deck Infra B", "deck_unit_a", "instance_id"]:
		assert_false(opponent_serialized.contains(secret), "opponent decision view leaks %s" % secret)
	var lines: Array = UiBoardView.pending_lines(opponent_marker, opponent_view, 1)
	assert_true(not lines.is_empty())
	var marker_text := " ".join(lines)
	assert_false(marker_text.contains("Deck Unit A"))
	assert_true(marker_text.contains("Deck Selection"))
	# Owner response entries render from the owner projection; non-owner marker has none.
	assert_eq(UiDecisionModal.response_entries(opponent_marker, {}).size(), 0)
	assert_eq(
		UiDecisionModal.response_entries((owner_view["pending_decisions"] as Array)[0], {}).size(),
		4,
		"owner projection includes legal responses to show buttons"
	)


func test_action_view_answer_summary_for_hidden_zone_search() -> void:
	var decision := _owner_decision("look_top_select")
	var summary: String = UiActionView.response_summary("hidden_zone_search", decision, {"instance_ids": [5, 6]}, {})
	assert_eq(summary, "Deck Unit A, Deck Infra B")
	var label: String = (
		UiActionView
		. action_label(
			{
				"actor": 0,
				"type": "answer_decision",
				"payload":
				{
					"decision_id": 33,
					"decision_kind": "hidden_zone_search",
					"response": {"instance_ids": []},
				},
			},
			{},
			{},
			decision
		)
	)
	assert_true(label.contains("hidden_zone_search"))
	assert_true(label.contains("Decline"))
