extends "res://tests/framework/test_case.gd"
## RESET-15 UI smoke: generic decision modal helpers cover every decision kind
## using only projected PlayerView data (no rules in UI).

const UiChoiceModals = preload("res://src/ui/choice_modals.gd")
const UiDecisionModal = preload("res://src/ui/decision_modal.gd")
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
		{
			"decision_id": 27,
			"kind": "hidden_zone_search",
			"seat": 0,
			"prompt": "Look at the top 3 cards of your deck",
			"context": {"mode": "look_top_select"},
			"options":
			[
				{
					"option_id": "card_10",
					"instance_id": 10,
					"card_id": "deck_card_a",
					"name": "Deck Card A",
					"label": "Deck Card A",
					"zone": "deck",
					"kind": "unit",
				},
				{
					"option_id": "card_11",
					"instance_id": 11,
					"card_id": "deck_card_b",
					"name": "Deck Card B",
					"label": "Deck Card B",
					"zone": "deck",
					"kind": "unit",
				},
			],
			"min": 1,
			"max": 1,
			"optional": true,
			"legal_responses": [{"instance_ids": []}, {"instance_ids": [10]}, {"instance_ids": [11]}],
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
	assert_eq(seen_kinds.size(), 7, "all seven launch decision kinds have UI smoke coverage")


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


func test_opponent_chooser_decision_modal_works_for_responding_seat() -> void:
	var unit := {
		"card_id": "modal_unit",
		"name": "Modal Unit",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"effects": [],
		"abilities": [],
	}
	var directive := {
		"card_id": "modal_chooser_directive",
		"name": "Opponent Chooses Directive",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 0,
		"toughness": 0,
		"effects":
		[
			{
				"op": "return_to_hand",
				"target": {"scope": "friendly_unit", "min": 1, "max": 1, "chooser": "opponent"},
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
				"match_id": "ui_opponent_chooser_smoke",
				"seed": 5,
				"first_player_seat": 0,
				"players":
				[
					{"name": "P1", "primary_faction": "industry", "deck_config": [directive]},
					{"name": "P2", "primary_faction": "military", "deck_config": [unit]},
				],
			}
		)
	)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	for card_id in ["modal_unit_a", "modal_unit_b"]:
		var config := unit.duplicate(true)
		config["card_id"] = card_id
		var iid: int = engine._create_card_instance(0, config, "battlefield")
		engine.state.get_player(0)["zones"]["battlefield"].append(iid)
		var card: Dictionary = engine.state.card_instances[str(iid)]
		card["zone"] = "battlefield"
		card["face_up"] = true
		card["ready"] = true
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	assert_true(not hand.is_empty(), "directive is in hand")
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
		),
		"chooser directive plays"
	)
	var opponent_view: Dictionary = engine.get_player_view(1)
	var controller_view: Dictionary = engine.get_player_view(0)
	assert_eq(UiActionView.deciding_seat_for_view(opponent_view), 1)
	assert_eq(UiActionView.deciding_seat_for_view(controller_view), 1)
	assert_true(UiActionView.can_seat_act_for_view(opponent_view, 1))
	assert_false(UiActionView.can_seat_act_for_view(controller_view, 0))
	var model: Dictionary = UiDecisionModal.modal_model(opponent_view, 1)
	assert_true(bool(model.get("visible", false)), "responding human sees decision modal")
	assert_true(bool(model.get("owner", false)), "responding seat owns the modal")
	assert_eq(str(model.get("kind", "")), "choose_targets")
	assert_eq((model.get("entries", []) as Array).size(), 2, "opponent modal has one button per legal target")
	var controller_model: Dictionary = UiDecisionModal.modal_model(controller_view, 0)
	assert_true(bool(controller_model.get("neutral", false)), "controller sees neutral opponent-deciding notice")
	assert_true((controller_model.get("entries", []) as Array).is_empty())
	var notice: Dictionary = UiDecisionModal.opponent_notice(controller_view, 0)
	assert_false(notice.is_empty())
	var entries: Array = UiChoiceModals.decision_response_entries(opponent_view, 1)
	assert_eq(entries.size(), 2)
	var chosen_action: Dictionary = (entries[0] as Dictionary).get("action", {})
	assert_eq(str(chosen_action.get("type", "")), "answer_decision")
	assert_eq(int(chosen_action.get("actor", -1)), 1, "modal submits answer as responding opponent seat")
	var to_submit: Dictionary = chosen_action.duplicate(true)
	to_submit["action_id"] = int(engine.state.next_action_id)
	var resolved: Dictionary = engine.submit_action(to_submit)
	assert_true(resolved.get("ok", false), "modal-built answer resolves: %s" % str(resolved))


func test_arena_shows_reopen_button_when_canonical_decision_minimized() -> void:
	var UiArenaViewScript = load("res://src/ui/arena_view.gd")
	var arena = UiArenaViewScript.new()
	var pending := {
		"kind": "choose_cards",
		"seat": 0,
		"source": "hand",
		"min": 1,
		"max": 1,
		"allowed_instance_ids": [101],
		"prompt": "Choose a card.",
	}
	var view := _view_with_decision(pending, 0)
	view["active_seat"] = 0
	view["phase"] = 3
	var legal := [
		{"type": "choose_cards", "actor": 0, "instance_ids": [101]},
		{"type": "choose_cards", "actor": 0, "instance_ids": []},
	]
	arena.update_view(view, {}, {}, 0, -1, -1, legal, {}, {}, true)
	var found := false
	for child in arena._primary_box.get_children():
		if child is Button and str((child as Button).text) == "Open Decision":
			found = true
			break
	assert_true(found, "minimized canonical decision should expose a reopen button")
	arena.free()
