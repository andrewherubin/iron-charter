extends "res://tests/framework/test_case.gd"
## RESET-15 UI smoke: generic decision modal helpers cover every decision kind
## using only projected PlayerView data (no rules in UI).

const UiChoiceModals = preload("res://src/ui/choice_modals.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _view_with_decision(decision: Dictionary, seat: int = 0) -> Dictionary:
	var p0 := {
		"seat": 0,
		"name": "You",
		"life": 30,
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


func _decisions() -> Array:
	return [
		{
			"decision_id": 21,
			"kind": "choose_cards",
			"seat": 0,
			"prompt": "Choose a card",
			"options":
			[
				{
					"option_id": "card_1",
					"instance_id": 1,
					"card_id": "card_a",
					"name": "Card A",
					"label": "Card A",
					"zone": "hand",
					"kind": "unit",
				},
				{
					"option_id": "card_2",
					"instance_id": 2,
					"card_id": "card_b",
					"name": "Card B",
					"label": "Card B",
					"zone": "hand",
					"kind": "unit",
				},
			],
			"min": 1,
			"max": 1,
			"legal_responses": [{"instance_ids": [1]}, {"instance_ids": [2]}],
		},
		{
			"decision_id": 22,
			"kind": "choose_mode",
			"seat": 0,
			"prompt": "Choose a mode",
			"options":
			[
				{"option_id": "mode_0", "mode": 0, "label": "Gain life"},
				{"option_id": "mode_1", "mode": 1, "label": "Draw card"},
			],
			"legal_responses": [{"option_id": "mode_0"}, {"option_id": "mode_1"}],
		},
		{
			"decision_id": 23,
			"kind": "choose_targets",
			"seat": 0,
			"prompt": "Choose a target",
			"options":
			[
				{"option_id": "target_0", "target": {"instance_id": 5}, "label": "Unit A"},
				{"option_id": "target_1", "target": {"instance_id": 6}, "label": "Unit B"},
			],
			"legal_responses": [{"targets": [{"instance_id": 5}]}, {"targets": [{"instance_id": 6}]}],
		},
		{
			"decision_id": 24,
			"kind": "confirm",
			"seat": 0,
			"prompt": "Use optional effect?",
			"options": [{"option_id": "yes", "label": "Yes"}, {"option_id": "no", "label": "No"}],
			"legal_responses": [{"accepted": true}, {"accepted": false}],
		},
		{
			"decision_id": 25,
			"kind": "pay_cost",
			"seat": 0,
			"prompt": "Pay cost?",
			"options": [{"option_id": "pay", "label": "Pay"}, {"option_id": "decline", "label": "Decline"}],
			"legal_responses": [{"pay": true}, {"pay": false}],
		},
		{
			"decision_id": 26,
			"kind": "order_items",
			"seat": 0,
			"prompt": "Order your triggers",
			"options":
			[
				{"option_id": "trigger_0", "item_index": 0, "label": "Trigger A"},
				{"option_id": "trigger_1", "item_index": 1, "label": "Trigger B"},
			],
			"legal_responses": [{"order": [0, 1]}, {"order": [1, 0]}],
		},
	]


func test_generic_modal_entries_cover_every_decision_kind() -> void:
	var seen_kinds: Array = []
	for raw_decision in _decisions():
		var decision: Dictionary = raw_decision
		var kind := str(decision.get("kind", ""))
		seen_kinds.append(kind)
		var view := _view_with_decision(decision)
		var entries: Array = UiChoiceModals.decision_response_entries(view, 0)
		assert_eq(
			entries.size(),
			(decision.get("legal_responses", []) as Array).size(),
			"%s modal exposes one button per legal response" % kind
		)
		for raw_entry in entries:
			var entry: Dictionary = raw_entry
			var label := str(entry.get("label", ""))
			assert_true(label != "", "%s modal button has a label" % kind)
			var action: Dictionary = entry.get("action", {})
			assert_eq(str(action.get("type", "")), "answer_decision")
			assert_eq(int(action.get("actor", -1)), 0)
			var payload: Dictionary = action.get("payload", {})
			assert_eq(int(payload.get("decision_id", -1)), int(decision.get("decision_id", -2)))
			assert_true(payload.has("response"), "%s modal action carries a response" % kind)
		# Prompt text and pending lines are readable.
		assert_true(str(UiPresenter.pending_prompt(decision)).contains("Prompt:"))
		assert_false(UiBoardView.pending_lines(decision, view, 0).is_empty())
		assert_eq(UiActionView.deciding_seat_for_view(view), 0)
		assert_eq(UiActionView.pending_decision_for_view(view), decision)
		assert_true(
			(UiActionContext.auto_end_phase_action([], view, 0) as Dictionary).is_empty(),
			"canonical pending decision blocks auto end phase"
		)
		# Answer action labels are readable in generic action lists too.
		var first_entry: Dictionary = entries[0]
		var first_action: Dictionary = first_entry.get("action", {})
		var action_label := UiActionView.action_label(first_action, {}, {}, decision)
		assert_true(action_label.contains("answer_decision") or action_label.contains("Answer"))
	assert_eq(seen_kinds.size(), 6, "all six launch decision kinds have UI smoke coverage")


func test_modal_entries_are_owner_only_and_redacted_for_opponents() -> void:
	for raw_decision in _decisions():
		var decision: Dictionary = raw_decision
		var view := _view_with_decision(decision, 0)
		assert_true(UiChoiceModals.decision_response_entries(view, 1).is_empty(), "non-owner gets no decision buttons")
		# Opponent projection is the minimal marker shape.
		var marker := {
			"decision_id": int(decision.get("decision_id", 0)),
			"kind": str(decision.get("kind", "")),
			"seat": 0,
		}
		var opp_view := _view_with_decision(marker, 1)
		assert_true(UiChoiceModals.decision_response_entries(opp_view, 1).is_empty())
		assert_false(UiBoardView.pending_lines(marker, opp_view, 1).is_empty())
		assert_eq(UiActionView.deciding_seat_for_view(opp_view), 0)
	var view_stub := _view_with_decision(_decisions()[0], 0)
	assert_true(UiChoiceModals.open_generic_decision({"_view": {}, "_human_seat": 0}) == false)
	assert_true(UiChoiceModals.open_generic_decision({"_view": view_stub, "_human_seat": 1}) == false)


func test_real_engine_pending_decision_projects_ui_entries() -> void:
	var directive := {
		"card_id": "ui_directive",
		"name": "UI Directive",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 0,
		"toughness": 0,
		"effects":
		[
			{
				"op": "choose_one",
				"modes":
				[
					{"label": "Gain 1", "effects": [{"op": "gain_life", "amount": 1}]},
					{"label": "Gain 2", "effects": [{"op": "gain_life", "amount": 2}]},
				],
			}
		],
		"trigger": "",
		"may": false,
		"abilities": [],
	}
	var engine = (
		GameEngineScript
		. create_match(
			{
				"match_id": "ui_smoke",
				"seed": 3,
				"first_player_seat": 0,
				"players":
				[
					{"name": "P1", "primary_faction": "industry", "deck_config": [directive]},
					{"name": "P2", "primary_faction": "military", "deck_config": []},
				],
			}
		)
	)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	assert_eq(hand.size(), 1)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": 4,
					"actor": 0,
					"type": "play_directive",
					"payload": {"instance_id": int(hand[0]), "payment": {}},
				}
			)
			. get("ok", false)
		)
	)
	var owner_view: Dictionary = engine.get_player_view(0)
	var entries: Array = UiChoiceModals.decision_response_entries(owner_view, 0)
	assert_eq(entries.size(), 2, "owner modal has both mode buttons")
	var chosen_action: Dictionary = (entries[1] as Dictionary).get("action", {})
	var to_submit: Dictionary = chosen_action.duplicate(true)
	to_submit["action_id"] = int(engine.state.next_action_id)
	var answer := engine.submit_action(to_submit)
	assert_true(answer.get("ok", false), "modal-built answer action is accepted: %s" % str(answer))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 32)
	var opponent_view: Dictionary = engine.get_player_view(1)
	assert_true(UiChoiceModals.decision_response_entries(opponent_view, 1).is_empty())
