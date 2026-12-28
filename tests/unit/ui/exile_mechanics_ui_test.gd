extends "res://tests/framework/test_case.gd"
## Deterministic UI helper/arena coverage for I-51..I-54 mechanics:
## public Exile pile, new status/badge/detail copy, motion plans, target selection,
## pile drag/drop, and real-engine showcase-card legal-action integration.

const UiBoardView = preload("res://src/ui/board_view.gd")
const UiCardPresentation = preload("res://src/ui/card_presentation.gd")
const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiDragDrop = preload("res://src/ui/drag_drop.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")
const UiArenaPiles = preload("res://src/ui/arena_piles.gd")
const UiArenaFeedback = preload("res://src/ui/arena_feedback.gd")
const UiCopy = preload("res://src/ui/ui_copy.gd")
const UiPileButton = preload("res://src/ui/pile_button.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const CheckpointScript = preload("res://src/core/checkpoint.gd")


func _unit(
	iid: int, card_id: String, name: String, zone: String, seat: int = 0, faction: String = "industry"
) -> Dictionary:
	return {
		"instance_id": iid,
		"card_id": card_id,
		"name": name,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 1, "pips": {faction: 1}},
		"power": 2,
		"toughness": 2,
		"base_power": 2,
		"base_toughness": 2,
		"damage": 0,
		"ready": zone == "battlefield",
		"committed": false,
		"summoning_sick": false,
		"zone": zone,
		"owner_seat": seat,
		"controller_seat": seat,
		"face_up": zone != "hand",
		"abilities": [],
	}


func _player_view(seat: int, name: String, faction: String, cards_by_zone: Dictionary) -> Dictionary:
	var zones := {
		"deck": {"count": 20},
		"hand": {"count": 0, "cards": []},
		"battlefield": {"count": 0, "cards": []},
		"processing_zone": {"count": 0, "cards": []},
		"graveyard": {"count": 0, "cards": []},
		"exile": {"count": 0, "cards": []},
		"operation_zone": {"count": 0, "cards": []},
		"leader_zone": {"count": 0, "cards": []},
	}
	for zone_name in cards_by_zone.keys():
		var cards = cards_by_zone[zone_name]
		zones[zone_name] = {"count": (cards as Array).size(), "cards": cards}
	return {
		"seat": seat,
		"name": name,
		"status": 0,
		"primary_faction": faction,
		"secondary_faction": "",
		"life": 30,
		"shield": 0,
		"debt": 0,
		"resources": {faction: {"capacity": 2, "available": 1}},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"leader": {"instance_id": -1},
		"doctrine": {"id": ""},
		"zones": zones,
		"zone_counts":
		{
			"deck": 20,
			"hand": 0,
			"battlefield": 0,
			"processing_zone": 0,
			"graveyard": 0,
			"exile": 0,
			"operation_zone": 0,
			"leader_zone": 0,
		},
	}


func _exile_ui_view() -> Dictionary:
	var p0 := _player_view(
		0,
		"You",
		"government",
		{
			"exile": [_unit(101, "gov_card_11", "Exiled Aide", "exile", 0, "government")],
			"graveyard": [_unit(102, "gov_card_02", "Spent Clerk", "graveyard", 0, "government")],
		}
	)
	var p1 := _player_view(
		1, "AI", "military", {"exile": [_unit(202, "mil_card_03", "Captured Raider", "exile", 1, "military")]}
	)
	return {
		"viewer_seat": 0,
		"active_seat": 0,
		"phase": 3,
		"turn_number": 2,
		"game_over": false,
		"pending_decision": {},
		"players": [p0, p1],
		"you": p0,
	}


func test_exile_pile_copy_report_layout_tile_and_click() -> void:
	assert_eq(UiCopy.pile_title("exile"), "EXILE")
	assert_eq(UiCopy.pile_short_title("exile"), "EXILE")
	assert_eq(UiCopy.pile_short_title("graveyard"), "GRAVE")
	assert_true(UiCopy.pile_description("exile").contains("Face-up"))
	assert_true(UiCopy.pile_description("exile").contains("Public"))
	var view := _exile_ui_view()
	var content := {
		"cards_by_id":
		{
			"gov_card_11": {"name": "Exiled Aide", "type": "unit", "factions": ["government"]},
			"mil_card_03": {"name": "Captured Raider", "type": "unit", "factions": ["military"]},
		}
	}
	var lookup := UiBoardView.card_lookup(view)
	assert_true(lookup.has("101"), "own exiled cards are visible to the lookup")
	assert_true(lookup.has("202"), "opponent exiled cards are public and visible")
	var own_report := UiBoardView.pile_report(view, content, 0, "exile", 0)
	assert_eq(str(own_report.get("title", "")), "YOUR EXILE")
	assert_true(str(own_report.get("subtitle", "")).contains("Face-up"))
	var own_entries: Array = own_report.get("entries", [])
	assert_eq(own_entries.size(), 1)
	assert_true(str(own_entries[0]).contains("Exiled Aide"))
	assert_true(str(own_entries[0]).contains("Exiled"))
	assert_eq(own_report.get("cards", []), [101])
	assert_true(str(own_report.get("note", "")).contains("1 card"))
	var opp_report := UiBoardView.pile_report(view, content, 1, "exile", 0)
	assert_eq(str(opp_report.get("title", "")), "OPPONENT EXILE")
	var opp_entries: Array = opp_report.get("entries", [])
	assert_eq(opp_entries.size(), 1)
	assert_true(str(opp_entries[0]).contains("Captured Raider"))
	assert_true(str(opp_entries[0]).contains("Exiled"))
	assert_eq(opp_report.get("cards", []), [202])
	var empty_view := _exile_ui_view()
	(empty_view["players"][1]["zones"]["exile"] as Dictionary)["cards"] = []
	(empty_view["players"][1]["zones"]["exile"] as Dictionary)["count"] = 0
	var empty_report := UiBoardView.pile_report(empty_view, content, 1, "exile", 0)
	assert_eq(str(empty_report.get("note", "")), "Empty.")

	var arena := UiArenaView.new()
	arena.update_view(view, lookup, content, 0, -1, -1, [], {}, {}, false)
	var own_tile := arena._section_for(arena._player, "exile")
	assert_true(own_tile["panel"] is UiPileButton, "exile tile is a clickable pile/drop button")
	assert_eq((own_tile["title"] as Label).text, "EXILE")
	assert_eq((own_tile["count"] as Label).text, "1 card")
	assert_eq((own_tile["preview"] as Control).get_child_count(), 1, "exile tile previews the top card face")
	assert_true((own_tile["preview"] as Control).custom_minimum_size.x <= 34.0, "tile preview stays compact")
	var tooltip := (own_tile["panel"] as Control).tooltip_text
	assert_true(tooltip.contains("EXILE"))
	assert_true(tooltip.contains("Public"))
	assert_true(tooltip.contains("Top card: Exiled Aide"))
	var opp_tile := arena._section_for(arena._opponent, "exile")
	assert_eq((opp_tile["title"] as Label).text, "EXILE")
	assert_eq((opp_tile["count"] as Label).text, "1 card")
	assert_eq((opp_tile["preview"] as Control).get_child_count(), 1)
	var clicks: Array = []
	arena.pile_clicked.connect(func(zone_name: String, prefix: String): clicks.append([zone_name, prefix]))
	(own_tile["panel"] as Button).pressed.emit()
	(opp_tile["panel"] as Button).pressed.emit()
	assert_eq(clicks, [["exile", "player"], ["exile", "opponent"]])
	arena.update_view({}, {}, {}, 0, -1, -1, [], {}, {}, false)
	assert_eq((own_tile["count"] as Label).text, "0", "reset clears the exile tile")
	arena.free()


func test_new_mechanic_card_status_badges_and_details() -> void:
	var exile_ward := {
		"kind": "unit",
		"zone": "battlefield",
		"ready": true,
		"pinned": true,
		"exile_on_death": true,
		"factions": ["government"],
	}
	var badges := UiCardPresentation.status_badges(exile_ward)
	var kinds: Array = []
	for badge in badges:
		kinds.append(str(badge.get("kind", "")))
	assert_eq(kinds, ["ready", "pinned", "exile_on_death"], "pinned badge retained; exile-on-death badge added")
	assert_eq(str(badges[2].get("text", "")), "EXILE ON DEATH")
	var processed := {
		"kind": "unit",
		"zone": "processing_zone",
		"processed_faction": "industry",
		"factions": ["industry"],
	}
	var processed_badges := UiCardPresentation.status_badges(processed)
	assert_eq(str(processed_badges[0].get("kind", "")), "processed")
	assert_eq(str(processed_badges[0].get("text", "")), "PROCESSED: Industry")
	var exiled_badges := UiCardPresentation.status_badges({"kind": "unit", "zone": "exile"})
	assert_eq(str(exiled_badges[0].get("kind", "")), "exiled")
	assert_eq(str(exiled_badges[0].get("text", "")), "EXILED")
	var token_badges := UiCardPresentation.status_badges({"kind": "unit", "zone": "battlefield", "is_token": true})
	var token_kinds: Array = []
	for badge in token_badges:
		token_kinds.append(str(badge.get("kind", "")))
	assert_true(token_kinds.has("token"))
	assert_eq(
		UiCardPresentation.type_line({"kind": "unit", "is_token": true, "factions": ["industry"]}), "TOKEN · Industry"
	)
	var grave_def := {
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Estate Claims",
				"trigger": "card_entered_graveyard",
				"condition": "another_card",
				"source_zone": "graveyard",
			}
		]
	}
	assert_eq(UiCardPresentation.source_zone_hints({}, grave_def), ["Graveyard"])
	assert_eq(UiCardPresentation.source_zone_hints({}, {}), [])

	var grave_ability := {
		"kind": "triggered",
		"name": "Estate Claims",
		"trigger": "card_entered_graveyard",
		"condition": "another_card",
		"source_zone": "graveyard",
		"once_per_turn": true,
	}
	var grave_text := UiBoardView.ability_text(grave_ability)
	assert_true(grave_text.contains("Estate Claims"))
	assert_true(grave_text.contains("when a card enters a Graveyard"))
	assert_true(grave_text.contains("while in Graveyard"))
	assert_true(grave_text.contains("if another card"))
	assert_true(grave_text.contains("once per turn"))
	assert_true(UiBoardView.friendly_trigger("card_entered_graveyard").contains("Graveyard"))
	assert_true(UiBoardView.friendly_trigger("processing_left").contains("Processing Zone"))
	assert_true(UiBoardView.friendly_trigger("unit_sacrificed").contains("unit is sacrificed"))
	assert_true(UiBoardView.friendly_trigger("permanent_sacrificed").contains("permanent is sacrificed"))
	assert_true(UiBoardView.friendly_trigger("leader_sacrificed").contains("Leader is sacrificed"))
	var sacrificed_ability := {
		"kind": "triggered",
		"name": "Blood Tithe",
		"trigger": "unit_sacrificed",
		"condition": "sacrificed_nontoken",
	}
	var sacrificed_text := UiBoardView.ability_text(sacrificed_ability)
	assert_true(sacrificed_text.contains("when a unit is sacrificed"))
	assert_true(sacrificed_text.contains("not a token"))

	var viewed_cards := {
		"1":
		{
			"instance_id": 1,
			"card_id": "com_card_11",
			"name": "Probate Executor",
			"kind": "unit",
			"zone": "graveyard",
			"factions": ["commerce"],
			"toughness": 2,
			"power": 2,
			"abilities": [grave_ability],
		},
		"2":
		{
			"instance_id": 2,
			"card_id": "gov_card_12",
			"name": "Bunker Warden",
			"kind": "unit",
			"zone": "battlefield",
			"factions": ["government"],
			"toughness": 3,
			"power": 2,
			"exile_on_death": true,
			"ready": true,
		},
		"3":
		{
			"instance_id": 3,
			"card_id": "token_worker",
			"name": "Foundry Worker",
			"kind": "unit",
			"zone": "battlefield",
			"factions": ["industry"],
			"toughness": 1,
			"power": 1,
			"is_token": true,
			"ready": true,
		},
	}
	var detail_view := {
		"players":
		[
			{
				"seat": 0,
				"zones":
				{
					"graveyard": {"count": 1, "cards": [viewed_cards["1"]]},
					"battlefield": {"count": 2, "cards": [viewed_cards["2"], viewed_cards["3"]]},
				},
			},
		]
	}
	var probate_detail := UiBoardView.detail_text(detail_view, viewed_cards, {}, 1, -1)
	assert_true(probate_detail.contains("Probate Executor"))
	assert_true(probate_detail.contains("While in Graveyard: this card's Graveyard abilities are active."))
	assert_true(probate_detail.contains("when a card enters a Graveyard"))
	assert_true(probate_detail.contains("while in Graveyard"))
	assert_true(probate_detail.contains("if another card"))
	assert_true(probate_detail.contains("Status: Graveyard"))
	var ward_detail := UiBoardView.detail_text(detail_view, viewed_cards, {}, 2, -1)
	assert_true(ward_detail.contains("Exile on death (destroyed: exile instead)"))
	var token_detail := UiBoardView.detail_text(detail_view, viewed_cards, {}, 3, -1)
	assert_true(token_detail.contains("Token · Industry"))
	assert_true(token_detail.contains("Token (ceases to exist when it leaves the battlefield)"))
	var exiled_card := _unit(4, "gov_card_11", "Ward Exiled", "exile", 1, "government")
	var exile_cards := {"4": exiled_card}
	var exile_view := {
		"players":
		[
			{"seat": 1, "zones": {"exile": {"count": 1, "cards": [exiled_card]}}},
		]
	}
	var exiled_detail := UiBoardView.detail_text(exile_view, exile_cards, {}, 4, -1)
	assert_true(exiled_detail.contains("Status: Exiled"))
	assert_true(UiBoardView.card_button_text(exile_ward).contains("exile on death"))
	assert_true(UiBoardView.card_button_text(viewed_cards["3"] as Dictionary).contains("token"))


func test_motion_plan_covers_new_mechanics_events() -> void:
	var events: Array = [
		{
			"type": "card_exiled",
			"actor": 0,
			"payload":
			{
				"instance_id": 21,
				"card_id": "victim",
				"owner_seat": 1,
				"from_zone": "battlefield",
				"reason": "exile",
				"token": false,
				"to_exile": true,
			},
		},
		{
			"type": "card_exiled",
			"actor": 0,
			"payload":
			{
				"instance_id": 22,
				"owner_seat": 1,
				"from_zone": "battlefield",
				"reason": "blink",
				"token": true,
				"to_exile": false,
			},
		},
		{
			"type": "card_returned_from_exile",
			"actor": 0,
			"payload": {"instance_id": 23, "owner_seat": 0, "to_zone": "hand", "reason": "return_from_exile"},
		},
		{
			"type": "exile_on_death_granted",
			"actor": 0,
			"payload": {"target_instance_id": 24, "duration": "while_source_on_battlefield"},
		},
		{
			"type": "card_reclaimed",
			"actor": 0,
			"payload":
			{
				"instance_id": 25,
				"owner_seat": 1,
				"destination": "hand",
				"resource_faction": "industry",
			},
		},
		{
			"type": "processing_left",
			"actor": 1,
			"payload":
			{
				"instance_id": 25,
				"owner_seat": 1,
				"resource_faction": "industry",
				"capacity_lost": 1,
			},
		},
		{
			"type": "resource_capacity_lost",
			"actor": 1,
			"payload": {"faction": "industry", "amount": 1, "instance_id": 25},
		},
		{"type": "token_removed", "actor": 0, "payload": {"target_instance_id": 26}},
		{
			"type": "status_added",
			"actor": 0,
			"payload": {"status_id": "pinned", "target_instance_id": 27, "reason": "pin"},
		},
		{"type": "shield_gained", "actor": 0, "payload": {"amount": 2, "shield": 3}},
		{"type": "debt_added", "actor": 0, "payload": {"target_seat": 1, "amount": 1, "debt": 2}},
		{
			"type": "unit_sacrificed",
			"actor": 0,
			"payload": {"instance_id": 28, "kind": "unit", "token": false},
		},
		{
			"type": "permanent_sacrificed",
			"actor": 0,
			"payload": {"instance_id": 29, "kind": "infrastructure", "token": true},
		},
		{"type": "leader_sacrificed", "actor": 0, "payload": {"instance_id": 30}},
		{
			"type": "leader_left_battlefield",
			"actor": 0,
			"payload": {"instance_id": 31, "reason": "sacrificed"},
		},
		{
			"type": "leader_left_battlefield",
			"actor": 0,
			"payload": {"instance_id": 32, "reason": "exiled"},
		},
	]
	var plan := UiMotion.plan_feedback(events, 0)
	assert_eq(plan.size(), events.size())
	var kinds: Array = []
	for spec in plan:
		kinds.append(str((spec as Dictionary).get("kind", "")))
	assert_eq(
		kinds,
		[
			"exile",
			"exile",
			"return_from_exile",
			"exile_on_death",
			"reclaimed",
			"processing_left",
			"resource_capacity_lost",
			"token_removed",
			"pinned",
			"shield",
			"debt",
			"sacrificed",
			"sacrificed",
			"sacrificed",
			"leader_left",
			"leader_left",
		]
	)
	assert_eq(int(plan[0].get("seat", -1)), 1)
	assert_eq(str(plan[0].get("from_zone", "")), "battlefield")
	assert_true(bool(plan[0].get("to_exile", false)))
	assert_true(bool(plan[1].get("token", false)))
	assert_false(bool(plan[1].get("to_exile", true)))
	assert_eq(int(plan[2].get("seat", -1)), 0)
	assert_eq(str(plan[2].get("to_zone", "")), "hand")
	assert_eq(int(plan[3].get("instance_id", -1)), 24)
	assert_eq(str(plan[3].get("duration", "")), "while_source_on_battlefield")
	assert_eq(int(plan[4].get("seat", -1)), 1)
	assert_eq(str(plan[4].get("target", "")), "hand")
	assert_eq(int(plan[5].get("capacity_lost", 0)), 1)
	assert_eq(int(plan[6].get("amount", 0)), 1)
	assert_eq(str(plan[6].get("faction", "")), "industry")
	assert_eq(int(plan[7].get("instance_id", -1)), 26)
	assert_eq(int(plan[8].get("instance_id", -1)), 27)
	assert_eq(int(plan[9].get("amount", 0)), 2)
	assert_eq(int(plan[9].get("total", 0)), 3)
	assert_eq(int(plan[10].get("seat", -1)), 1)
	assert_eq(int(plan[10].get("amount", 0)), 1)
	assert_eq(int(plan[11].get("instance_id", -1)), 28)
	assert_true(bool(plan[12].get("token", false)))
	assert_eq(str(plan[14].get("reason", "")), "sacrificed")
	assert_eq(str(plan[15].get("reason", "")), "exiled")
	# Executing every new plan kind against a headless arena must be safe (no-op without tree).
	var arena := UiArenaView.new()
	var view := _exile_ui_view()
	arena.update_view(view, UiBoardView.card_lookup(view), {}, 0, -1, -1, [], {}, {}, false)
	for spec in plan:
		UiArenaFeedback._execute(arena, spec as Dictionary)
	arena.free()


func _scope_fixture() -> Dictionary:
	var cards := {
		"10":
		{
			"instance_id": 10,
			"card_id": "writ",
			"name": "Writ of Exile",
			"kind": "directive",
			"zone": "hand",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"20":
		{
			"instance_id": 20,
			"name": "Reclaimer",
			"kind": "infrastructure",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"21":
		{
			"instance_id": 21,
			"name": "Enemy Unit",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"30":
		{
			"instance_id": 30,
			"name": "Enemy Grave Unit",
			"kind": "unit",
			"zone": "graveyard",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"31":
		{
			"instance_id": 31,
			"name": "Own Exiled Unit",
			"kind": "unit",
			"zone": "exile",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"32":
		{
			"instance_id": 32,
			"name": "Enemy Exiled Unit",
			"kind": "unit",
			"zone": "exile",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"33":
		{
			"instance_id": 33,
			"name": "Own Processed Unit",
			"kind": "unit",
			"zone": "processing_zone",
			"owner_seat": 0,
			"controller_seat": 0,
		},
		"34":
		{
			"instance_id": 34,
			"name": "Enemy Processed Unit",
			"kind": "unit",
			"zone": "processing_zone",
			"owner_seat": 1,
			"controller_seat": 1,
		},
		"40":
		{
			"instance_id": 40,
			"name": "Other Friendly Unit",
			"kind": "unit",
			"zone": "battlefield",
			"owner_seat": 0,
			"controller_seat": 0,
		},
	}
	var view := {"viewer_seat": 0, "players": [{"seat": 0}, {"seat": 1}]}
	var legal: Array = [
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 10, "payment": {}, "targets": [{"instance_id": 30}]},
		},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 10, "payment": {}, "targets": [{"instance_id": 31}]},
		},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 10, "payment": {}, "targets": [{"instance_id": 32}]},
		},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 20, "ability_index": 0, "payment": {}, "targets": [{"instance_id": 33}]},
		},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 20, "ability_index": 0, "payment": {}, "targets": [{"instance_id": 34}]},
		},
		{
			"actor": 0,
			"type": "activate_ability",
			"payload": {"instance_id": 20, "ability_index": 1, "payment": {}, "targets": [{"instance_id": 40}]},
		},
		{
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": 10, "payment": {}, "targets": [{"instance_id": 21}]},
		},
	]
	return {"view": view, "cards": cards, "legal": legal, "content": {}}


func test_new_scope_target_helpers_and_pile_drop_routing() -> void:
	var fixture := _scope_fixture()
	var view: Dictionary = fixture["view"]
	var cards: Dictionary = fixture["cards"]
	var legal: Array = fixture["legal"]
	var content: Dictionary = fixture["content"]
	for iid in [30, 31, 32, 33, 34, 40, 21]:
		assert_eq(
			UiActionContext.actions_targeting_card(legal, iid).size(),
			1,
			"card %d should have one legal targeting action" % iid
		)
	assert_eq(UiActionContext.actions_targeting_card(legal, 999).size(), 0)
	assert_eq(UiActionContext.actions_targeting_card(legal, -1).size(), 0)
	assert_eq(UiActionContext.targetable_card_ids(legal), [21, 30, 31, 32, 33, 34, 40])
	var targetable := UiActionContext.targetable_cards(legal)
	assert_eq((targetable["31"] as Array).size(), 1)
	assert_eq(str((UiActionContext.direct_target_action(legal, 31) as Dictionary).get("type", "")), "play_directive")
	var duplicate := legal.duplicate(true)
	duplicate.append(legal[1])
	assert_true(
		UiActionContext.direct_target_action(duplicate, 31).is_empty(), "ambiguous target actions must not auto-submit"
	)
	assert_eq(UiActionContext.actions_targeting_card(duplicate, 31).size(), 2)
	var own_exile_label := UiActionContext.friendly_label(legal[1] as Dictionary, cards, content, view)
	assert_true(own_exile_label.contains("Play Directive Writ of Exile"))
	assert_true(own_exile_label.contains("Own Exiled Unit"))
	var processed_label := UiActionContext.friendly_label(legal[4] as Dictionary, cards, content, view)
	assert_true(processed_label.contains("Reclaimer"))
	assert_true(processed_label.contains("Enemy Processed Unit"))
	assert_eq(UiActionView.target_choice_label(legal[4] as Dictionary, cards, content), "Target: Enemy Processed Unit")

	var enemy_exile_target := UiDragDrop.zone_target("opponent_exile", view, 0)
	assert_eq(str(enemy_exile_target.get("section", "")), "exile")
	assert_eq(int(enemy_exile_target.get("seat", -1)), 1)
	assert_eq(str(enemy_exile_target.get("label", "")), "Opponent Exile")
	assert_eq(str(UiDragDrop.zone_target("player_graveyard", view, 0).get("label", "")), "Your Graveyard")
	assert_eq(str(UiDragDrop.zone_target("opponent_processing_zone", view, 0).get("label", "")), "Opponent Processed")
	var writ_payload := UiDragDrop.card_payload(cards["10"] as Dictionary, {}, 10, 0, "player")
	var exile_drop := UiDragDrop.resolve_drop(legal, view, cards, content, writ_payload, enemy_exile_target)
	assert_true(exile_drop.get("ok", false), "directive drop onto opponent Exile should target an exiled card")
	assert_eq(
		int(
			(((exile_drop["action"] as Dictionary)["payload"] as Dictionary)["targets"] as Array)[0].get(
				"instance_id", -1
			)
		),
		32
	)
	var grave_drop := UiDragDrop.resolve_drop(
		legal, view, cards, content, writ_payload, UiDragDrop.zone_target("opponent_graveyard", view, 0)
	)
	assert_true(grave_drop.get("ok", false), "directive drop onto opponent Graveyard should target a graveyard card")
	assert_eq(
		int(
			(((grave_drop["action"] as Dictionary)["payload"] as Dictionary)["targets"] as Array)[0].get(
				"instance_id", -1
			)
		),
		30
	)
	var reclaimer_payload := UiDragDrop.card_payload(cards["20"] as Dictionary, {}, 20, 0, "player")
	var ability_drop := UiDragDrop.resolve_drop(
		legal, view, cards, content, reclaimer_payload, UiDragDrop.zone_target("opponent_processing_zone", view, 0)
	)
	assert_true(ability_drop.get("ok", false), "battlefield ability dropped on a pile should target a card in it")
	assert_eq(str((ability_drop["action"] as Dictionary).get("type", "")), "activate_ability")
	assert_eq(
		int(
			(((ability_drop["action"] as Dictionary)["payload"] as Dictionary)["targets"] as Array)[0].get(
				"instance_id", -1
			)
		),
		34
	)
	var wrong_side := UiDragDrop.resolve_drop(
		legal, view, cards, content, reclaimer_payload, UiDragDrop.zone_target("player_processing_zone", view, 0)
	)
	assert_true(wrong_side.get("ok", false), "same-side processed target should resolve for any_processed")
	assert_eq(
		int(
			(((wrong_side["action"] as Dictionary)["payload"] as Dictionary)["targets"] as Array)[0].get(
				"instance_id", -1
			)
		),
		33
	)
