extends "res://tests/framework/test_case.gd"
## RESET-22: UI reset presentation helpers (counters, tokens, keyword reminders,
## generic decision modal, combat preview/status, initiative/elimination) and
## headless arena/widget render smoke. No rules computations in UI.

const UiCounterBadges = preload("res://src/ui/counter_badges.gd")
const UiKeywordReminder = preload("res://src/ui/keyword_reminder.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiCardWidget = preload("res://src/ui/card_widget.gd")
const UiDecisionModal = preload("res://src/ui/decision_modal.gd")
const UiChoiceModals = preload("res://src/ui/choice_modals.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiPresenter = preload("res://src/ui/ui_presenter.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiTheme = preload("res://src/ui/theme.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")


class DecisionHost:
	extends RefCounted
	var _view: Dictionary = {}
	var _content: Dictionary = {}
	var _view_cards: Dictionary = {}
	var _human_seat: int = 0
	var _modal_kind: String = ""
	var _modal_title: String = ""
	var _modal_close: Button = Button.new()
	var _modal_body: VBoxContainer = VBoxContainer.new()
	var _submitted: Array = []
	var _opened: int = 0

	func _open_modal(kind: String, title: String, _closable: bool) -> void:
		_modal_kind = kind
		_modal_title = title
		_opened += 1
		for child in _modal_body.get_children():
			_modal_body.remove_child(child)
			child.queue_free()

	func _on_modal_action_pressed(action: Dictionary) -> void:
		_submitted.append(action)


func _view_with_decision(decision: Dictionary, seat: int = 0) -> Dictionary:
	var p0 := {"seat": 0, "name": "You", "life": 24, "status": 0, "zones": {"hand": {"count": 0, "cards": []}}}
	var p1 := p0.duplicate(true)
	p1["seat"] = 1
	p1["name"] = "Opponent"
	return {
		"viewer_seat": seat,
		"active_seat": 0,
		"phase": 3,
		"turn_number": 2,
		"rules_mode": "legacy",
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
			"prompt": "Choose cards",
			"options":
			[
				{"option_id": "card_1", "instance_id": 1, "name": "Card A", "label": "Card A", "zone": "hand"},
				{"option_id": "card_2", "instance_id": 2, "name": "Card B", "label": "Card B", "zone": "graveyard"},
			],
			"min": 1,
			"max": 2,
			"optional": false,
			"legal_responses": [{"instance_ids": [1]}, {"instance_ids": [2]}, {"instance_ids": [1, 2]}],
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
				{"option_id": "target_1", "target": {"seat": 1}, "label": "Opponent"},
			],
			"min": 1,
			"max": 1,
			"legal_responses": [{"targets": [{"instance_id": 5}]}, {"targets": [{"seat": 1}]}],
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
			"cost":
			[
				{"type": "commit", "target": "self_unit"},
				{"type": "spend_counter", "counter": "command", "amount": 2},
				{"type": "lose_life", "amount": 1},
			],
			"options": [],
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


func _reset_player(overrides: Dictionary = {}) -> Dictionary:
	var player := {
		"seat": 0,
		"name": "You",
		"status": 0,
		"primary_faction": "government",
		"life": 12,
		"shield": 0,
		"debt": 2,
		"ward": 1,
		"command": 2,
		"leverage": 3,
		"counters": {"debt": 2, "ward": 1, "command": 2, "leverage": 3},
		"debt_projection": {"payment": 2, "life_loss": 0, "life_after": 12, "debt": 2},
		"resources": {"government": {"capacity": 2, "available": 1}},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"zones":
		{
			"deck": {"count": 0, "cards": []},
			"hand": {"count": 0, "cards": []},
			"battlefield": {"count": 0, "cards": []},
			"processing_zone": {"count": 0, "cards": []},
			"operation_zone": {"count": 0, "cards": []},
			"graveyard": {"count": 0, "cards": []},
			"exile": {"count": 0, "cards": []},
			"leader_zone": {"count": 0, "cards": []},
		},
	}
	for key in overrides.keys():
		player[key] = overrides[key]
	return player


func _reset_view(player_override: Dictionary = {}) -> Dictionary:
	var p0 := _reset_player(player_override)
	var p1 := _reset_player({"seat": 1, "name": "Opponent", "status": 0})
	p1["debt"] = 1
	p1["counters"] = {"debt": 1}
	p1["debt_projection"] = {"payment": 1, "life_loss": 0, "life_after": 12, "debt": 1}
	return {
		"viewer_seat": 0,
		"active_seat": 0,
		"first_player_seat": 0,
		"phase": 3,
		"turn_number": 3,
		"rules_mode": "reset",
		"game_over": false,
		"pending_decision": {},
		"pending_decisions": [],
		"you": p0,
		"players": [p0, p1],
	}


func test_counter_badges_rules_caps_tooltips_and_legacy_isolation() -> void:
	assert_eq(UiCounterBadges.counter_info("debt").get("cap", -1), 2)
	assert_eq(UiCounterBadges.counter_info("command").get("cap", -1), 5)
	assert_eq(UiCounterBadges.counter_info("leverage").get("cap", -1), 6)
	assert_eq(UiCounterBadges.counter_info("ward").get("cap", -1), -1)
	var debt_rules := UiCounterBadges.counter_rules("debt")
	assert_true(debt_rules.contains("cap 2"))
	assert_true(debt_rules.contains("lose_life"))
	assert_true(debt_rules.contains("clears"))
	assert_false(debt_rules.contains("persists"))
	var ward_rules := UiCounterBadges.counter_rules("ward")
	assert_true(ward_rules.contains("absorbs damage"))
	assert_true(ward_rules.contains("expires at start of your next turn"))
	assert_true(ward_rules.contains("lose_life"))
	var player := _reset_player({"shield": 4})
	var badges := UiCounterBadges.player_badges(player)
	assert_eq(badges.size(), 4, "only Debt/Ward/Command/Leverage appear; legacy Shield is not rendered")
	var ids: Array = []
	for raw_badge in badges:
		var badge: Dictionary = raw_badge
		ids.append(str(badge.get("id", "")))
		assert_true(str(badge.get("tooltip", "")) != "", "badge has rules tooltip")
		assert_true(str(badge.get("rules_text", "")) != "", "badge has rules text")
	assert_eq(ids, ["debt", "ward", "command", "leverage"])
	assert_eq(str(badges[0].get("text", "")), "DEBT 2/2")
	assert_eq(str(badges[1].get("text", "")), "WARD 1")
	assert_eq(str(badges[2].get("text", "")), "COMMAND 2/5")
	assert_eq(str(badges[2].get("short_text", "")), "CMD 2/5")
	assert_eq(str(badges[3].get("text", "")), "LEVERAGE 3/6")
	assert_true(str(badges[0].get("tooltip", "")).contains("projected life loss"))
	assert_false(UiCounterBadges.player_summary(player).contains("Shield"))
	var label_node := UiCounterBadges.badge_label(badges[1], 11)
	assert_eq(label_node.text, "WARD 1")
	assert_true(label_node.tooltip_text.contains("absorbs damage"))
	label_node.free()
	assert_eq(UiCounterBadges.counter_value({"counters": {"ward": 2}}, "ward"), 2)
	assert_eq(UiCounterBadges.seat_counter(_reset_view(), 1, "debt"), 1)


func test_debt_projection_lethal_preview_and_elimination_cleanup() -> void:
	var safe := _reset_player()
	var projection := UiCounterBadges.debt_projection(safe)
	assert_true(bool(projection.get("available", false)))
	assert_eq(int(projection.get("payment", -1)), 2)
	assert_eq(int(projection.get("life_loss", -1)), 0)
	assert_false(bool(projection.get("lethal", true)))
	assert_true(str(projection.get("summary", "")).contains("projected payment 2"))
	assert_true(str(projection.get("summary", "")).contains("projected life loss 0"))
	var preview := UiCounterBadges.debt_preview_badge(safe)
	assert_true(str(preview.get("text", "")).contains("Start: pay 2"))
	assert_true(str(preview.get("tooltip", "")).contains("Debt (cap 2)"))
	assert_false(str(preview.get("tooltip", "")).contains("persists"))
	var lethal_player := _reset_player(
		{
			"life": 1,
			"debt": 2,
			"counters": {"debt": 2},
			"debt_projection": {"payment": 1, "life_loss": 1, "life_after": 0, "debt": 2},
		}
	)
	var lethal := UiCounterBadges.debt_projection(lethal_player)
	assert_true(bool(lethal.get("lethal", false)))
	assert_eq(str(lethal.get("severity", "")), "lethal")
	assert_true(str(lethal.get("summary", "")).contains("LETHAL"))
	assert_true(str(lethal.get("summary", "")).contains("life after 0"))
	var lethal_badge := UiCounterBadges.debt_preview_badge(lethal_player)
	assert_true(str(lethal_badge.get("text", "")).contains("LETHAL"))
	assert_eq(lethal_badge.get("color", Color.BLACK), UiTheme.RED)
	var debt_badge: Dictionary = UiCounterBadges.player_badges(lethal_player)[0]
	assert_true(bool(debt_badge.get("lethal", false)))
	assert_true(str(debt_badge.get("tooltip", "")).contains("LETHAL"))
	var no_debt := UiCounterBadges.debt_projection(_reset_player({"debt": 0, "counters": {}}))
	assert_eq(str(no_debt.get("summary", "")), "No Debt.")
	assert_true(UiCounterBadges.debt_preview_badge({"life": 10, "debt": 0}).is_empty())
	var eliminated := _reset_player({"status": 1, "life": 0})
	var cleanup := UiCounterBadges.elimination_summary(eliminated)
	assert_true(bool(cleanup.get("eliminated", false)))
	assert_true(bool(cleanup.get("cleanup", false)))
	assert_true(str(cleanup.get("text", "")).contains("ELIMINATED"))
	assert_true(str(cleanup.get("tooltip", "")).contains("counters"))
	assert_true(str(cleanup.get("tooltip", "")).contains("pending decisions"))
	var eliminated_badges := UiCounterBadges.display_badges(eliminated)
	var has_elim := false
	for raw_badge in eliminated_badges:
		if str((raw_badge as Dictionary).get("id", "")) == "elimination":
			has_elim = true
	assert_true(has_elim, "elimination badge is part of player display badges")


func test_initiative_indicator_config_active_and_legacy_hidden() -> void:
	var view := _reset_view()
	view["players"][0]["turn"]["initiative_bonus"] = 1
	var active := UiCounterBadges.initiative_indicator(view, 0, {"second_player_bonus_capacity_turns": 2})
	assert_true(bool(active.get("visible", false)))
	assert_true(bool(active.get("active", false)))
	assert_eq(int(active.get("seat", -1)), 1)
	assert_eq(int(active.get("bonus_turns", -1)), 2)
	assert_true(str(active.get("text", "")).contains("Initiative"))
	assert_true(str(active.get("short_text", "")).contains("INITIATIVE"))
	assert_true(str(active.get("tooltip", "")).contains("temporary capacity"))
	assert_true(str(active.get("tooltip", "")).contains("End E3"))
	var configured := UiCounterBadges.initiative_indicator(
		_reset_view(), 0, {"second_player_bonus_capacity_turns": 1, "second_player_first_turn_extra_draw": 1}
	)
	assert_true(bool(configured.get("visible", false)))
	assert_false(bool(configured.get("active", true)))
	assert_eq(int(configured.get("bonus_turns", -1)), 1)
	assert_eq(int(configured.get("extra_draw", -1)), 1)
	assert_true(str(configured.get("text", "")).contains("first 1 turn"))
	assert_true(str(configured.get("tooltip", "")).contains("extra first-turn draw"))
	var disabled := UiCounterBadges.initiative_indicator(
		_reset_view(), 0, {"second_player_bonus_capacity_turns": 0, "second_player_first_turn_extra_draw": 0}
	)
	assert_false(bool(disabled.get("visible", true)))
	assert_true(str(disabled.get("text", "")).contains("none"))
	var legacy := UiCounterBadges.initiative_indicator({"rules_mode": "legacy", "active_seat": 0}, 0)
	assert_false(bool(legacy.get("visible", true)))
	var formats := {
		"formats":
		{
			"standard":
			{
				"id": "standard",
				"tags": ["standard", "reset", "gen01"],
				"second_player_bonus_capacity_turns": 2,
				"second_player_first_turn_extra_draw": 0,
			},
		},
	}
	var config := UiCounterBadges.format_config_from_content(formats)
	assert_eq(int(config.get("second_player_bonus_capacity_turns", -1)), 2)


func test_keyword_reminders_registry_definitions_and_reminder_text() -> void:
	var definitions := UiKeywordReminder.load_registry_definitions()
	assert_eq(definitions.size(), 13, "13 launch keywords come from the registry")
	assert_eq(UiKeywordReminder.launch_ids().size(), 13)
	for keyword_id in UiKeywordReminder.launch_ids():
		var def: Dictionary = definitions.get(keyword_id, {})
		assert_true(str(def.get("name", "")) != "", "%s has display name" % keyword_id)
		assert_true(str(def.get("reminder", "")).contains("{n}"), "%s reminder has N placeholder" % keyword_id)
	assert_eq(
		UiKeywordReminder.reminder_text("muster", 2),
		"When this unit enters from your hand, create 2 1/1 Citizen tokens."
	)
	assert_eq(
		UiKeywordReminder.reminder_text("vigil", 1),
		"When this unit blocks, the blocked attacker gets -1 power until end of turn."
	)
	assert_true(UiKeywordReminder.tooltip("breakthrough", 2).contains("Breakthrough 2"))
	assert_true(UiKeywordReminder.tooltip("breakthrough", 2).contains("up to 2 excess combat damage"))
	var content := {
		"keywords_by_id":
		{
			"muster":
			{
				"id": "muster",
				"name": "Muster",
				"description": "When this unit enters from your hand, create N 1/1 Citizen tokens.",
			},
		},
	}
	assert_eq(
		UiKeywordReminder.reminder_text("muster", 2, content),
		"When this unit enters from your hand, create 2 1/1 Citizen tokens.",
		"compiled keyword descriptions normalize N to params"
	)
	var card := {"keywords": [{"id": "muster", "params": {"n": 2}}, {"id": "overclock", "amount": 1}]}
	var refs := UiKeywordReminder.keyword_refs(card)
	assert_eq(refs.size(), 2)
	assert_eq(int((refs[0] as Dictionary).get("amount", 0)), 2)
	var reminders := UiKeywordReminder.reminders_for(card)
	assert_eq(reminders.size(), 1, "legacy keywords without registry definitions are skipped safely")
	assert_true(str((reminders[0] as Dictionary).get("line", "")).contains("Muster 2"))
	var lines := UiKeywordReminder.reminder_lines(card)
	assert_eq(lines.size(), 1)
	assert_true(UiKeywordReminder.all_launch_lines().size() == 13)


func test_token_visuals_counters_flags_and_keyword_card_presentation() -> void:
	var citizen := {
		"instance_id": 50,
		"card_id": "citizen_token",
		"name": "Citizen",
		"kind": "unit",
		"is_token": true,
		"zone": "battlefield",
		"power": 1,
		"toughness": 1,
		"ready": true,
	}
	var citizen_profile := UiCardPresentation.token_profile(citizen)
	assert_true(bool(citizen_profile.get("launch_token", false)))
	assert_eq(str(citizen_profile.get("name", "")), "Citizen")
	assert_false((citizen_profile.get("flags", []) as Array).has("cannot_block"))
	var conscript := {
		"instance_id": 51,
		"card_id": "conscript_token",
		"name": "Conscript",
		"kind": "unit",
		"is_token": true,
		"zone": "battlefield",
		"power": 1,
		"toughness": 1,
		"capability_flags": ["cannot_block", "must_attack"],
		"ready": true,
		"counters": {"+1/+1": 2},
		"statuses": {"pinned": true},
	}
	var conscript_profile := UiCardPresentation.token_profile(conscript)
	assert_true(bool(conscript_profile.get("launch_token", false)))
	assert_eq(conscript_profile.get("flags", []), ["cannot_block", "must_attack"])
	assert_eq(conscript_profile.get("flag_labels", []), ["Cannot block", "Must attack"])
	assert_true(str(conscript_profile.get("tooltip", "")).contains("Cannot block"))
	assert_true(str(conscript_profile.get("tooltip", "")).contains("Must attack if able"))
	var badges := UiCardPresentation.status_badges(conscript)
	var kinds: Array = []
	for raw_badge in badges:
		kinds.append(str((raw_badge as Dictionary).get("kind", "")))
	assert_true(kinds.has("pinned"))
	assert_true(kinds.has("token"))
	assert_true(kinds.has("cannot_block"))
	assert_true(kinds.has("must_attack"))
	assert_true(kinds.has("counter"))
	var counter_badge: Dictionary = badges[kinds.find("counter")]
	assert_eq(str(counter_badge.get("text", "")), "+1/+1 x2")
	assert_true(str(counter_badge.get("tooltip", "")).contains("+1 power and +1 toughness"))
	var counters := UiCardPresentation.card_counters(conscript)
	assert_eq(counters.size(), 1)
	assert_eq(int((counters[0] as Dictionary).get("amount", 0)), 2)
	var keyword_card := {
		"card_id": "gov_u_tax_assessor",
		"name": "Tax Assessor",
		"kind": "unit",
		"factions": ["government"],
		"power": 1,
		"toughness": 2,
		"keywords": [{"id": "muster", "params": {"n": 2}}],
	}
	var labels := UiCardPresentation.keyword_labels(keyword_card)
	assert_eq(labels, ["Muster 2"])
	var rules := UiCardPresentation.rules_text(keyword_card, {})
	assert_true(rules.contains("create 2 1/1 Citizen tokens"))
	var tooltip := UiCardPresentation.card_tooltip(keyword_card)
	assert_true(tooltip.contains("Muster 2"))
	assert_true(tooltip.contains("When this unit enters from your hand"))
	var token_tooltip := UiCardPresentation.card_tooltip(conscript)
	assert_true(token_tooltip.contains("Conscript token"))
	assert_true(token_tooltip.contains("+1/+1 x2"))
	assert_true(token_tooltip.contains("Pinned"))
	var widget := UiCardWidget.new()
	widget.configure(keyword_card, {}, 7, UiCardWidget.Mode.BATTLEFIELD, {"content": {}})
	assert_true(widget.tooltip_text.contains("Muster 2"))
	widget.configure(conscript, {}, 8, UiCardWidget.Mode.ZOOM, {})
	assert_true(widget.tooltip_text.contains("Must attack if able"))
	widget.free()


func test_board_detail_pending_and_resource_reset_copy_legacy_safe() -> void:
	var view := _reset_view()
	var cards := {
		"51":
		{
			"instance_id": 51,
			"card_id": "conscript_token",
			"name": "Conscript",
			"kind": "unit",
			"is_token": true,
			"zone": "battlefield",
			"factions": [],
			"power": 3,
			"toughness": 3,
			"base_power": 1,
			"base_toughness": 1,
			"capability_flags": ["cannot_block", "must_attack"],
			"counters": {"+1/+1": 2},
			"statuses": {"pinned": true},
			"pinned": true,
			"ready": true,
		},
		"52":
		{
			"instance_id": 52,
			"card_id": "gov_u_tax_assessor",
			"name": "Tax Assessor",
			"kind": "unit",
			"zone": "battlefield",
			"factions": ["government"],
			"power": 1,
			"toughness": 2,
			"keywords": [{"id": "muster", "params": {"n": 2}}],
			"ready": true,
		},
	}
	view["players"][0]["zones"]["battlefield"] = {"count": 2, "cards": [cards["51"], cards["52"]]}
	var detail := UiBoardView.detail_text(view, cards, {}, 51, -1)
	assert_true(detail.contains("Token profile: Conscript"))
	assert_true(detail.contains("Flags: Cannot block, Must attack"))
	assert_true(detail.contains("Counters: +1/+1 x2"))
	assert_true(detail.contains("Pinned (cannot attack or block"))
	assert_true(detail.contains("can still be targeted and use abilities"))
	var keyword_detail := UiBoardView.detail_text(view, cards, {}, 52, -1)
	assert_true(keyword_detail.contains("Keywords:"))
	assert_true(keyword_detail.contains("Muster 2"))
	assert_true(keyword_detail.contains("create 2 1/1 Citizen tokens"))
	assert_true(UiBoardView.card_status_markers(cards["51"] as Dictionary).contains("+1/+1x2"))
	assert_true(UiBoardView.card_status_markers(cards["51"] as Dictionary).contains("cannot_block"))
	var summary := UiBoardView.resource_summary(view["players"][0] as Dictionary, true)
	assert_true(summary.contains("Debt 2"))
	assert_true(summary.contains("Ward 1"))
	assert_true(summary.contains("Command 2"))
	assert_true(summary.contains("Leverage 3"))
	assert_false(summary.contains("Shield"))
	var legacy := {"resources": {"industry": {"capacity": 1, "available": 1}}, "shield": 3, "debt": 2}
	assert_eq(UiBoardView.resource_summary(legacy), "IND 1/1, Shield 3, Debt 2", "legacy fixture summary preserved")
	var owner_marker := {"decision_id": 9, "kind": "choose_cards", "seat": 0}
	var opponent_view := _view_with_decision(owner_marker, 1)
	var lines := UiBoardView.pending_lines(owner_marker, opponent_view, 1)
	var text := "\n".join(lines)
	assert_true(text.contains("Opponent decision: Choose Cards"))
	assert_true(text.contains("Waiting for opponent"))
	var pay := _decisions()[4] as Dictionary
	var pay_lines := "\n".join(UiBoardView.pending_lines(pay, _view_with_decision(pay), 0))
	assert_true(pay_lines.contains("Cost: Exert this unit"))
	assert_true(pay_lines.contains("Spend 2 Command"))
	assert_true(pay_lines.contains("Lose 1 life"))


func test_decision_modal_model_all_six_kinds_and_cost_components() -> void:
	var seen_kinds: Array = []
	for raw_decision in _decisions():
		var decision: Dictionary = raw_decision
		var kind := str(decision.get("kind", ""))
		seen_kinds.append(kind)
		var view := _view_with_decision(decision)
		var model := UiDecisionModal.modal_model(view, 0)
		assert_true(bool(model.get("visible", false)), "%s model visible" % kind)
		assert_true(bool(model.get("owner", false)), "%s model owned" % kind)
		assert_eq(str(model.get("kind", "")), kind)
		assert_true(str(model.get("instructions", "")) != "", "%s has instructions" % kind)
		var entries: Array = model.get("entries", [])
		assert_eq(
			entries.size(),
			(decision.get("legal_responses", []) as Array).size(),
			"%s exposes one entry per legal response" % kind
		)
		for raw_entry in entries:
			var entry: Dictionary = raw_entry
			assert_true(str(entry.get("label", "")) != "", "%s entry label" % kind)
			var action: Dictionary = entry.get("action", {})
			assert_eq(str(action.get("type", "")), "answer_decision")
			assert_eq(str((action.get("payload", {}) as Dictionary).get("decision_kind", "")), kind)
			assert_eq(int(action.get("actor", -1)), 0)
	assert_eq(seen_kinds.size(), 6, "all six launch decision kinds covered")
	var choose_cards_model := UiDecisionModal.modal_model(_view_with_decision(_decisions()[0] as Dictionary), 0)
	assert_true(str(choose_cards_model.get("instructions", "")).contains("1–2 cards"))
	var card_options: Array = choose_cards_model.get("options", [])
	assert_eq(card_options.size(), 2)
	assert_eq(str((card_options[0] as Dictionary).get("zone_label", "")), "hand")
	assert_eq(str((card_options[1] as Dictionary).get("zone_label", "")), "graveyard")
	var multi_entries: Array = choose_cards_model.get("entries", [])
	var multi_label := str((multi_entries[2] as Dictionary).get("label", ""))
	assert_true(multi_label.contains("Card A") and multi_label.contains("Card B"))
	var pay_model := UiDecisionModal.modal_model(_view_with_decision(_decisions()[4] as Dictionary), 0)
	assert_eq(pay_model.get("cost_lines", []), ["Exert this unit", "Spend 2 Command", "Lose 1 life"])
	var pay_entries: Array = pay_model.get("entries", [])
	assert_true(str((pay_entries[0] as Dictionary).get("label", "")).contains("Pay — Exert this unit"))
	assert_eq(str((pay_entries[1] as Dictionary).get("label", "")), "Decline")
	var resource_cost := UiPresenter.friendly_cost_components({"generic": 1, "pips": {"government": 1}})
	assert_eq(resource_cost, ["1 generic + 1 Government"])
	var all_components := (
		UiPresenter
		. friendly_cost_components(
			[
				{"type": "sacrifice", "target": "other_unit"},
				{"type": "discard", "amount": 1},
				{"type": "exile", "amount": 1},
				{"type": "remove_counter", "counter": "+1/+1", "amount": 2},
			]
		)
	)
	assert_eq(
		all_components, ["Sacrifice another friendly unit", "Discard 1 card", "Exile 1 card", "Remove 2 +1/+1 counters"]
	)
	var order_entries: Array = UiDecisionModal.response_entries(_decisions()[5] as Dictionary)
	assert_true(str((order_entries[1] as Dictionary).get("label", "")).contains("Trigger B > Trigger A"))
	assert_eq(UiDecisionModal.reorder_indices([0, 1, 2], 1, -1), [1, 0, 2])
	assert_eq(UiDecisionModal.reorder_indices([0, 1], 0, -1), [0, 1])
	assert_eq(UiDecisionModal.kind_label("pay_cost"), "Pay Cost")
	assert_eq(UiPresenter.decision_kind_label("order_items"), "Order Items")


func test_decision_modal_opponent_neutral_and_hidden_info_fail_closed() -> void:
	var secret_decision := {
		"decision_id": 77,
		"kind": "choose_cards",
		"seat": 1,
		"prompt": "Secret HIDDEN_PROMPT",
		"options": [{"instance_id": 99, "label": "SECRET_HAND_CARD"}],
		"legal_responses": [{"instance_ids": [99]}],
	}
	var view := _view_with_decision(secret_decision, 0)
	var model := UiDecisionModal.modal_model(view, 0)
	assert_true(bool(model.get("visible", false)))
	assert_true(bool(model.get("neutral", false)))
	assert_false(bool(model.get("owner", true)))
	assert_eq(model.get("options", []), [])
	assert_eq(model.get("entries", []), [])
	assert_false(str(model.get("prompt", "")).contains("HIDDEN_PROMPT"))
	assert_false(str(model.get("prompt", "")).contains("SECRET_HAND_CARD"))
	var notice := UiDecisionModal.opponent_notice(view, 0)
	assert_true(bool(notice.get("neutral", false)))
	assert_true(str(notice.get("text", "")).contains("Choose Cards"))
	assert_false(str(notice.get("text", "")).contains("HIDDEN_PROMPT"))
	var marker := {"decision_id": 77, "kind": "choose_cards", "seat": 1}
	var marker_view := _view_with_decision(marker, 0)
	var marker_lines := "\n".join(UiBoardView.pending_lines(marker, marker_view, 0))
	assert_true(marker_lines.contains("Waiting for opponent"))
	assert_false(marker_lines.contains("SECRET_HAND_CARD"))
	var host := DecisionHost.new()
	host._view = view
	host._human_seat = 0
	assert_false(UiChoiceModals.open_generic_decision(host), "non-owner cannot open decision modal")
	assert_eq(host._opened, 0)
	assert_true(UiChoiceModals.decision_response_entries(view, 0).is_empty())
	host._modal_body.free()
	host._modal_close.free()


func test_decision_modal_open_host_wires_answer_decision_for_owner() -> void:
	var order_decision := _decisions()[5] as Dictionary
	var host := DecisionHost.new()
	host._view = _view_with_decision(order_decision)
	host._human_seat = 0
	assert_true(UiChoiceModals.open_generic_decision(host))
	assert_eq(host._modal_kind, "decision")
	assert_eq(host._modal_title, "DECISION REQUIRED")
	assert_eq(host._modal_close.text, "Minimize")
	assert_true(_find_button_with_text(host._modal_body, "Confirm Order") != null)
	var confirm := _find_button_with_text(host._modal_body, "Confirm Order")
	confirm.pressed.emit()
	assert_eq(host._submitted.size(), 1)
	var action: Dictionary = host._submitted[0]
	assert_eq(str(action.get("type", "")), "answer_decision")
	assert_eq(str((action.get("payload", {}) as Dictionary).get("decision_kind", "")), "order_items")
	assert_eq(((action.get("payload", {}) as Dictionary).get("response", {}) as Dictionary).get("order", []), [0, 1])
	var pay_host := DecisionHost.new()
	var pay_decision := _decisions()[4] as Dictionary
	pay_host._view = _view_with_decision(pay_decision)
	pay_host._human_seat = 0
	assert_true(UiChoiceModals.open_generic_decision(pay_host))
	assert_true(_find_label_containing(pay_host._modal_body, "Cost: Exert this unit") != null)
	assert_true(_find_button_containing(pay_host._modal_body, "Pay — Exert this unit") != null)
	_find_button_with_text(pay_host._modal_body, "Decline").pressed.emit()
	assert_eq(pay_host._submitted.size(), 1)
	assert_true(
		str(((pay_host._submitted[0] as Dictionary).get("payload", {}) as Dictionary).get("response", {})).contains(
			"false"
		)
	)
	host._modal_body.free()
	host._modal_close.free()
	pay_host._modal_body.free()
	pay_host._modal_close.free()


func _find_button_with_text(node: Node, text: String) -> Button:
	for child in node.get_children():
		if child is Button and (child as Button).text == text:
			return child as Button
		var nested := _find_button_with_text(child, text)
		if nested != null:
			return nested
	return null


func _find_button_containing(node: Node, text: String) -> Button:
	for child in node.get_children():
		if child is Button and (child as Button).text.contains(text):
			return child as Button
		var nested := _find_button_containing(child, text)
		if nested != null:
			return nested
	return null


func _find_label_containing(node: Node, text: String) -> Label:
	for child in node.get_children():
		if child is Label and (child as Label).text.contains(text):
			return child as Label
		var nested := _find_label_containing(child, text)
		if nested != null:
			return nested
	return null


func test_combat_preview_ward_vigil_breakthrough_and_status_summary() -> void:
	var pending := {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 900, "target_seat": 1}],
		"blockers": [{"blocker_instance_id": 901, "attacker_instance_id": 900, "defender_seat": 1}],
		"pending_defenders": [],
	}
	var cards := {
		"900":
		{
			"instance_id": 900,
			"name": "Siege Engine",
			"power": 8,
			"base_power": 6,
			"toughness": 5,
			"keywords": [{"id": "breakthrough", "params": {"n": 2}}],
		},
		"901":
		{
			"instance_id": 901,
			"name": "Vigil Guard",
			"power": 1,
			"toughness": 4,
			"keywords": [{"id": "vigil", "params": {"n": 2}}],
		},
	}
	var view := _reset_view({"life": 10, "ward": 1, "counters": {"ward": 1}})
	view["players"][1]["life"] = 10
	view["players"][1]["ward"] = 1
	view["players"][1]["counters"] = {"ward": 1}
	var previews := CombatUI.combat_preview(pending, cards, {}, view)
	var preview: Dictionary = previews["900"]
	assert_eq(int(preview.get("attacker_power", -1)), 8)
	assert_true(bool(preview.get("power_modified", false)))
	assert_eq(int(preview.get("base_power", -1)), 6)
	assert_eq(int(preview.get("breakthrough", -1)), 2)
	# Guard lethal 4, excess 4 -> player_damage 2, ward 1 absorbs 1, life damage 1.
	assert_eq(int(preview.get("total_lethal", -1)), 4)
	assert_eq(int(preview.get("player_damage", -1)), 2)
	assert_eq(int(preview.get("blocker_vigil", -1)), 2)
	assert_eq(int(preview.get("target_ward", -1)), 1)
	assert_eq(int(preview.get("ward_absorbed", -1)), 1)
	assert_eq(int(preview.get("life_damage", -1)), 1)
	var lines := CombatUI._combat_preview_lines(pending, cards, {}, view)
	assert_eq(lines.size(), 1)
	var line := str(lines[0])
	assert_true(line.contains("Siege Engine 8 power (base 6, modifiers +2)"))
	assert_true(line.contains("Vigil Guard takes 6 (lethal 4)"))
	assert_true(line.contains("Breakthrough 2"))
	assert_true(line.contains("P1 takes 2"))
	assert_true(line.contains("Ward absorbs 1, P1 loses 1 life"))
	assert_true(line.contains("Vigil -2 when blocking"))
	var combat_view := {
		"game_over": false,
		"rules_mode": "reset",
		"active_seat": 0,
		"pending_decision": pending,
		"players": view["players"],
		"you": view["players"][0],
	}
	var status := CombatUI.combat_status(combat_view, cards, 0, {})
	assert_true(bool(status.get("active", false)))
	assert_true(str(status.get("text", "")).contains("Resolve Combat"))
	assert_true(str(status.get("text", "")).contains("Ward absorbs 1"))
	assert_true((status.get("previews", {}) as Dictionary).has("900"))
	var summary := CombatUI.combat_summary(combat_view, cards, 0, {}, {})
	assert_true(summary.contains("Ward absorbs 1"))
	# Full Ward absorption (no life loss) and no Ward case.
	view["players"][1]["ward"] = 5
	view["players"][1]["counters"] = {"ward": 5}
	var absorbed_previews: Dictionary = CombatUI.combat_preview(pending, cards, {}, view)
	var absorbed_all: Dictionary = absorbed_previews["900"]
	assert_eq(int(absorbed_all.get("ward_absorbed", -1)), 2)
	assert_eq(int(absorbed_all.get("life_damage", -1)), 0)
	var all_line := str(CombatUI._combat_preview_lines(pending, cards, {}, view)[0])
	assert_true(all_line.contains("Ward absorbs 2 (no life loss)"))
	var no_ward := str(CombatUI._combat_preview_lines(pending, cards, {}, {})[0])
	assert_false(no_ward.contains("Ward"))


func test_arena_reset_badges_initiative_elimination_and_legacy_safe() -> void:
	var arena := UiArenaView.new()
	var view := _reset_view({"turn": {"has_processed": false, "doctrine_activated": false, "initiative_bonus": 1}})
	view["players"][1]["status"] = 1
	view["players"][1]["life"] = 0
	view["players"][1]["debt"] = 0
	view["players"][1]["counters"] = {}
	var content := {
		"formats":
		{
			"standard":
			{
				"id": "standard",
				"tags": ["standard", "reset", "gen01"],
				"second_player_bonus_capacity_turns": 2,
				"second_player_first_turn_extra_draw": 0,
			},
		},
	}
	arena.update_view(view, {}, content, 0, -1, -1, [], {}, {}, false)
	var player_side: Dictionary = arena._player
	assert_true((player_side["reset_counters"] as Control).visible, "reset counter box visible")
	var labels: Array[String] = []
	var tooltips: Array[String] = []
	_collect_labels(player_side["reset_counters"], labels, tooltips)
	assert_true(labels.has("DEBT 2/2"))
	assert_true(labels.has("WARD 1"))
	assert_true(labels.has("CMD 2/5"))
	assert_true(labels.has("LEV 3/6"))
	assert_true(labels.has("Start: pay 2, no life loss"))
	var combined_tips := "\n".join(tooltips)
	assert_true(combined_tips.contains("absorbs damage"))
	assert_true(combined_tips.contains("expires at start of your next turn"))
	assert_true(combined_tips.contains("Debt (cap 2)"))
	assert_false((player_side["shield"] as Control).visible, "legacy shield badge hidden in reset presentation")
	assert_false((player_side["debt"] as Control).visible, "legacy debt label hidden in reset presentation")
	var opponent_labels: Array[String] = []
	var opponent_tips: Array[String] = []
	_collect_labels(arena._opponent["reset_counters"], opponent_labels, opponent_tips)
	assert_true(opponent_labels.has("ELIMINATED"), "eliminated opponent shows cleanup badge")
	var opponent_side_tip := (arena._opponent["status"] as Label).tooltip_text
	assert_true(opponent_side_tip.contains("pending decisions"))
	assert_true(arena._initiative_label.visible, "initiative indicator visible in reset view")
	assert_true(arena._initiative_label.text.contains("INITIATIVE"))
	assert_true(arena._initiative_label.tooltip_text.contains("temporary capacity"))
	# Legacy fixture keeps legacy shield/debt labels and hides reset badge box.
	var legacy_arena := UiArenaView.new()
	var legacy_player := _reset_player({"shield": 2, "debt": 1, "counters": {"debt": 1}, "ward": 0})
	legacy_player["turn"] = {"has_processed": false, "doctrine_activated": false}
	var legacy_view := {
		"viewer_seat": 0,
		"active_seat": 0,
		"phase": 3,
		"turn_number": 1,
		"game_over": false,
		"pending_decision": {},
		"players": [legacy_player],
		"you": legacy_player,
	}
	legacy_arena.update_view(legacy_view, {}, {}, 0, -1, -1, [], {}, {}, false)
	assert_false((legacy_arena._player["reset_counters"] as Control).visible)
	assert_true((legacy_arena._player["shield"] as Control).visible)
	assert_eq((legacy_arena._player["shield"] as Label).text, "SHD 2")
	assert_true((legacy_arena._player["debt"] as Control).visible)
	assert_eq((legacy_arena._player["debt"] as Label).text, "DEBT 1")
	assert_false(legacy_arena._initiative_label.visible)
	arena.free()
	legacy_arena.free()


func _collect_labels(node: Node, labels: Array[String], tooltips: Array[String]) -> void:
	for child in node.get_children():
		if child is Label:
			labels.append((child as Label).text)
			tooltips.append((child as Label).tooltip_text)
		_collect_labels(child, labels, tooltips)


func test_help_copy_reset_mechanics_and_readability_helpers() -> void:
	var combined := ""
	for raw_section in UiCopy.help_sections():
		var section: Dictionary = raw_section
		for raw_line in section.get("lines", []):
			combined += str(raw_line) + "\n"
	for needle in [
		"Debt",
		"Ward",
		"Command",
		"Leverage",
		"Exert",
		"Pinned",
		"Citizen",
		"Conscript",
		"Cannot block",
		"Must attack",
		"Breakthrough",
		"Vigil",
		"initiative",
	]:
		assert_true(combined.contains(needle), "reset help copy mentions %s" % needle)
	assert_false(combined.contains("Edict"), "no Edict UI row/copy at launch")
	assert_false(combined.contains("Shield"), "no Shield behavior in reset help copy")
	var dark_text := UiTheme.readable_text_on(Color(0.05, 0.06, 0.08, 1))
	assert_true(dark_text.v > 0.8, "light text on dark background")
	var light_text := UiTheme.readable_text_on(Color(0.95, 0.9, 0.8, 1))
	assert_eq(light_text, UiTheme.INK)
