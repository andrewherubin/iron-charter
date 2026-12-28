extends "res://tests/framework/test_case.gd"

const UiBoardView = preload("res://src/ui/board_view.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _unit(iid: int, card_id: String, name: String, zone: String) -> Dictionary:
	return {
		"instance_id": iid,
		"card_id": card_id,
		"name": name,
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 1, "pips": {"industry": 1}},
		"power": 2,
		"toughness": 2,
		"base_power": 2,
		"base_toughness": 2,
		"damage": 0,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"zone": zone,
		"abilities": [{"name": "Retaliate", "kind": "triggered"}],
	}


func _leader(iid: int, card_id: String, name: String, faction: String) -> Dictionary:
	return {
		"instance_id": iid,
		"card_id": card_id,
		"name": name,
		"kind": "leader",
		"factions": [faction],
		"cost": {"generic": 3, "pips": {faction: 2}},
		"power": 4,
		"toughness": 4,
		"damage": 0,
		"ready": false,
		"committed": false,
		"summoning_sick": false,
		"zone": "leader_zone",
		"abilities": [{"name": "Charter Mark", "kind": "static"}],
	}


func _fake_view() -> Dictionary:
	var p0 := {
		"seat": 0,
		"name": "You",
		"status": 0,
		"primary_faction": "industry",
		"life": 30,
		"resources":
		{
			"industry": {"capacity": 2, "available": 1},
			"military": {"capacity": 0, "available": 0},
		},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"leader": {"instance_id": 100},
		"doctrine": {"id": "doc_ind"},
		"zones":
		{
			"deck": {"count": 30},
			"hand": {"count": 1, "cards": [_unit(1, "unit_a", "Hand Unit", "hand")]},
			"battlefield": {"count": 1, "cards": [_unit(2, "unit_a", "Forge Unit", "battlefield")]},
			"processing_zone": {"count": 1, "cards": [_unit(3, "unit_a", "Proc Unit", "processing_zone")]},
			"graveyard": {"count": 1, "cards": [_unit(4, "unit_a", "Discard Unit", "graveyard")]},
			"operation_zone":
			{
				"count": 1,
				"cards":
				[
					{
						"instance_id": 5,
						"card_id": "op_a",
						"name": "Forge Ambush",
						"kind": "operation",
						"factions": ["industry"],
						"face_up": false,
						"zone": "operation_zone",
						"effects": [{"op": "gain_life", "amount": 2}],
					},
				],
			},
			"leader_zone":
			{
				"count": 1,
				"cards": [_leader(100, "ind_leader_1", "Forge Vanguard", "industry")],
			},
		},
	}
	var p1 := {
		"seat": 1,
		"name": "AI",
		"status": 0,
		"primary_faction": "military",
		"life": 30,
		"resources": {"military": {"capacity": 1, "available": 1}},
		"turn": {"has_processed": false, "doctrine_activated": false},
		"leader": {"instance_id": 101},
		"doctrine": {"id": "doc_mil"},
		"zones":
		{
			"deck": {"count": 33},
			"hand": {"count": 4},
			"battlefield": {"count": 1, "cards": [_unit(20, "enemy_unit", "Enemy Unit", "battlefield")]},
			"processing_zone": {"count": 0, "cards": []},
			"graveyard": {"count": 0, "cards": []},
			"operation_zone":
			{
				"count": 2,
				"cards":
				[
					{"face_down": true},
					{
						"face_down": true,
						"instance_id": 999,
						"name": "Secret Operation",
						"kind": "operation",
					},
				],
			},
			"leader_zone":
			{
				"count": 1,
				"cards": [_leader(101, "mil_leader_1", "Command Vanguard", "military")],
			},
		},
	}
	return {"players": [p0, p1], "you": p0, "pending_decision": {}, "game_over": false}


func _content() -> Dictionary:
	return {
		"cards_by_id":
		{
			"unit_a":
			{
				"id": "unit_a",
				"name": "Unit Def",
				"type": "unit",
				"factions": ["industry"],
				"cost": {"generic": 1, "pips": {"industry": 1}},
				"stats": {"power": 2, "toughness": 2},
				"rules_text": "Reliable recruit.",
				"abilities":
				[
					{
						"kind": "static",
						"name": "Field Ready",
						"effects": [{"op": "gain_life", "amount": 0}],
					},
				],
			},
			"enemy_unit": {"id": "enemy_unit", "name": "Enemy Unit", "type": "unit", "abilities": []},
		},
		"leaders_by_id":
		{
			"ind_leader_1":
			{
				"id": "ind_leader_1",
				"name": "Forge Vanguard",
				"faction": "industry",
				"cost": {"generic": 3, "pips": {"industry": 2}},
				"stats": {"power": 4, "toughness": 4},
				"rules_text": "A proven leader on the field.",
				"abilities":
				[
					{
						"kind": "static",
						"name": "Charter Mark",
						"effects": [{"op": "gain_life", "amount": 0}],
					},
				],
			},
			"mil_leader_1": {"id": "mil_leader_1", "name": "Command Vanguard", "rules_text": "Mil."},
		},
		"doctrines_by_id":
		{
			"doc_ind":
			{
				"id": "doc_ind",
				"name": "Forge Charter",
				"faction": "industry",
				"rules_text": "Draw a card.",
				"persistent_effect":
				{
					"description": "Gain 1 Industry capacity.",
					"effects": [{"op": "gain_resource_capacity", "faction": "industry", "amount": 1}],
				},
				"activated_ability":
				{
					"kind": "activated",
					"name": "Directive Draw",
					"timing": "development",
					"cost": {"generic": 0, "pips": {"industry": 1}},
					"effects": [{"op": "draw_cards", "count": 1, "target": {"scope": "self"}}],
				},
			},
			"doc_mil":
			{
				"id": "doc_mil",
				"name": "Command Charter",
				"faction": "military",
				"rules_text": "Mil draw.",
				"persistent_effect": {"description": "Mil cap.", "effects": []},
				"activated_ability": {"kind": "activated", "name": "Mil Draw", "effects": []},
			},
		},
	}


func _engine_units(prefix: String, faction: String) -> Array:
	var cards: Array = []
	for i in range(6):
		(
			cards
			. append(
				{
					"card_id": "%s_%d" % [prefix, i],
					"name": "%s Unit %d" % [prefix, i],
					"kind": "unit",
					"factions": [faction],
					"cost": {"generic": 0, "pips": {}},
				}
			)
		)
	return cards


func _hidden_info_engine():
	var config := {
		"match_id": "ui_hidden",
		"seed": 3,
		"players":
		[
			{"name": "You", "primary_faction": "industry", "deck_config": _engine_units("ind", "industry")},
			{"name": "AI", "primary_faction": "military", "deck_config": _engine_units("mil", "military")},
		],
	}
	var engine = GameEngineScript.create_match(config)
	var started: Dictionary = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(started.get("ok", false), "start should succeed: %s" % str(started))
	return engine


func test_card_lookup_uses_only_visible_cards() -> void:
	var view := _fake_view()
	var cards: Dictionary = UiBoardView.card_lookup(view)
	assert_eq(cards.size(), 8)
	for key in ["1", "2", "3", "4", "5", "20", "100", "101"]:
		assert_true(cards.has(key), "visible card %s should be in lookup" % key)
	assert_false(cards.has("999"), "face-down operation must not be revealed by lookup")
	var engine = _hidden_info_engine()
	var real_view: Dictionary = engine.get_player_view(0)
	var real_cards: Dictionary = UiBoardView.card_lookup(real_view)
	var p1_hand: Array = engine.state.get_player(0)["zones"]["hand"]
	var p2_hand: Array = engine.state.get_player(1)["zones"]["hand"]
	assert_true(p1_hand.size() > 0)
	assert_true(p2_hand.size() > 0)
	assert_true(real_cards.has(str(int(p1_hand[0]))), "own hand is visible")
	assert_false(real_cards.has(str(int(p2_hand[0]))), "opponent hand must stay hidden")
	var p2_leader_iid := int(engine.state.get_player(1)["leader"]["instance_id"])
	assert_true(real_cards.has(str(p2_leader_iid)), "leader zone is public")
	var hidden_detail: String = UiBoardView.detail_text(real_view, real_cards, _content(), int(p2_hand[0]), -1)
	assert_eq(hidden_detail, "Card is hidden or unavailable.")


func test_resource_summary_markers_and_button_text() -> void:
	var view := _fake_view()
	var p0: Dictionary = view["players"][0]
	assert_eq(UiBoardView.resource_summary(p0), "IND 1/2")
	assert_false(UiBoardView.resource_summary(p0).contains("MIL"))
	var turn_flags: Dictionary = p0["turn"]
	turn_flags["has_processed"] = true
	turn_flags["doctrine_activated"] = true
	assert_eq(UiBoardView.resource_summary(p0), "IND 1/2 [processed, doctrine used]")
	assert_eq(UiBoardView.resource_summary({}), "(none)")
	assert_eq(UiBoardView.resource_summary({"resources": {"industry": {"capacity": 0, "available": 0}}}), "(none)")
	var card := {"ready": true, "committed": true, "summoning_sick": true, "damage": 2}
	assert_eq(UiBoardView.card_status_markers(card), "ready committed SS dmg:2")
	assert_eq(UiBoardView.card_status_markers({"pinned": true}), "pinned")
	var shielded := {"resources": {"industry": {"capacity": 1, "available": 1}}, "shield": 3, "debt": 2}
	assert_eq(UiBoardView.resource_summary(shielded), "IND 1/1, Shield 3, Debt 2")
	var with_generic := {
		"resources":
		{
			"industry": {"capacity": 1, "available": 1},
			"generic": {"capacity": 2, "available": 1},
		}
	}
	assert_eq(UiBoardView.resource_summary(with_generic), "IND 1/1, GEN 1/2")
	assert_eq(UiBoardView.card_status_markers({}), "")
	assert_eq(UiBoardView.card_status_markers({"committed": true}), "committed")
	var unit := _unit(2, "unit_a", "Forge Unit", "battlefield")
	unit["damage"] = 1
	var unit_text: String = UiBoardView.card_button_text(unit)
	assert_true(unit_text.contains("Forge Unit"))
	assert_true(unit_text.contains("[unit]"))
	assert_true(unit_text.contains("2/2"))
	assert_true(unit_text.contains("ready"))
	assert_true(unit_text.contains("dmg:1"))
	var leader := _leader(100, "ind_leader_1", "Forge Vanguard", "industry")
	var leader_text: String = UiBoardView.card_button_text(leader)
	assert_true(leader_text.contains("Forge Vanguard"))
	assert_true(leader_text.contains("[leader] 4/4"))
	var quiet := {"instance_id": 8, "name": "Quiet", "kind": "infrastructure"}
	assert_false(UiBoardView.card_button_text(quiet).contains("|"))


func test_ability_text_summarizes_ability_fields() -> void:
	var activated := {
		"kind": "activated",
		"name": "Strike",
		"timing": "development",
		"cost": {"generic": 0, "pips": {"industry": 1}},
		"once_per_turn": true,
		"effects":
		[
			{
				"op": "deal_damage_to_player",
				"amount": 2,
				"target": {"scope": "any_opponent"},
			},
		],
	}
	var text: String = UiBoardView.ability_text(activated)
	assert_true(text.contains("Strike"))
	assert_true(text.contains("Activated"))
	assert_true(text.contains("Development"))
	assert_true(text.contains("cost: 1 Industry"))
	assert_true(text.contains("once per turn"))
	assert_false(text.contains("deal_damage_to_player"))
	var triggered := {
		"kind": "triggered",
		"name": "Ambush",
		"trigger": "attacked",
		"effects": [{"op": "draw_cards", "count": 1, "target": {"scope": "self"}}],
	}
	var trigger_text: String = UiBoardView.ability_text(triggered)
	assert_true(trigger_text.contains("Triggered"))
	assert_true(trigger_text.contains("when attacked"))
	assert_false(trigger_text.contains("cost:"))
	assert_false(trigger_text.contains("draw_cards"))
	assert_false(trigger_text.contains("<null>"))
	assert_eq(UiBoardView.ability_text({"kind": "static", "name": "Charm"}), "Charm (Static)")
	var null_fields := {"kind": "activated", "name": "Tap", "timing": "development", "trigger": null}
	var null_text: String = UiBoardView.ability_text(null_fields)
	assert_eq(null_text, "Tap (Activated, Development)")
	assert_false(null_text.contains("<null>"))


func test_pending_lines_cover_combat_and_trigger_decisions() -> void:
	var view := _fake_view()
	var empty_lines: Array = UiBoardView.pending_lines({}, view, 0)
	assert_eq(empty_lines.size(), 0)
	var blocks := {
		"type": "combat",
		"step": "blocks",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 2, "target_seat": 1}],
		"blockers": [{"blocker_instance_id": 20, "attacker_instance_id": 2, "defender_seat": 1}],
		"pending_defenders": [1],
	}
	var block_text := "\n".join(UiBoardView.pending_lines(blocks, view, 0))
	assert_true(block_text.contains("blocks"))
	assert_true(block_text.contains("Forge Unit"))
	assert_true(block_text.contains("P1"))
	assert_true(block_text.contains("blocked by"))
	assert_true(block_text.contains("Enemy Unit"))
	assert_true(block_text.contains("Defenders to act: P1"))
	var resolve := {
		"type": "combat",
		"step": "resolve",
		"attacker_seat": 0,
		"declarations": [{"instance_id": 2, "target_seat": 1}],
		"blockers": [],
		"pending_defenders": [],
	}
	var resolve_text := "\n".join(UiBoardView.pending_lines(resolve, view, 0))
	assert_true(resolve_text.contains("resolve"))
	assert_true(resolve_text.contains("unblocked"))
	var own_op := {"type": "operation_trigger", "seat": 0, "instance_id": 5, "trigger": "turn_started"}
	var own_op_text := "\n".join(UiBoardView.pending_lines(own_op, view, 0))
	assert_true(own_op_text.contains("Forge Ambush"))
	assert_true(own_op_text.contains("turn starts"))
	assert_true(own_op_text.contains("You decide"))
	assert_false(own_op_text.contains("turn_started"))
	var hidden_op := {"type": "operation_trigger", "seat": 1, "instance_id": 999, "trigger": "attacked"}
	var hidden_op_text := "\n".join(UiBoardView.pending_lines(hidden_op, view, 0))
	assert_true(hidden_op_text.contains("Hidden operation"))
	assert_false(hidden_op_text.contains("Secret Operation"))
	assert_true(hidden_op_text.contains("AI decides"))
	var ability := {
		"type": "ability_trigger",
		"seat": 1,
		"source_instance_id": 2,
		"ability_index": 0,
		"trigger": "attacked",
	}
	var ability_text := "\n".join(UiBoardView.pending_lines(ability, view, 0))
	assert_true(ability_text.contains("Forge Unit"))
	assert_true(ability_text.contains("Retaliate"))
	assert_true(ability_text.contains("attacked"))
	var order_pending := {
		"type": "trigger_order",
		"seat": 0,
		"triggers":
		[
			{
				"index": 0,
				"source_kind": "operation",
				"source_instance_id": 5,
				"ability_index": -1,
				"trigger": "turn_started",
			},
			{
				"index": 1,
				"source_kind": "ability",
				"source_instance_id": 2,
				"ability_index": 0,
				"trigger": "attacked",
			},
		],
	}
	var order_text := "\n".join(UiBoardView.pending_lines(order_pending, view, 0))
	assert_true(order_text.contains("Order your triggers"))
	assert_true(order_text.contains("Forge Ambush"))
	assert_true(order_text.contains("turn starts"))
	assert_true(order_text.contains("Retaliate"))
	var hidden_order := {"type": "trigger_order", "seat": 1, "count": 2}
	var hidden_order_text := "\n".join(UiBoardView.pending_lines(hidden_order, view, 0))
	assert_true(hidden_order_text.contains("Trigger order pending"))
	assert_true(hidden_order_text.contains("2 trigger(s)"))
	assert_true(hidden_order_text.contains("AI decides"))
	assert_false(hidden_order_text.contains("Forge Ambush"))
	var other_text := "\n".join(UiBoardView.pending_lines({"type": "mystery", "step": "x"}, view, 0))
	assert_true(other_text.contains("Pending:"))


func test_pile_report_lists_graveyard_and_processed_cards_and_hides_private_piles() -> void:
	var view := _fake_view()
	var p0: Dictionary = view["players"][0]
	p0["zones"]["processing_zone"]["cards"][0]["processed_faction"] = "industry"
	var content: Dictionary = _content()
	var grave: Dictionary = UiBoardView.pile_report(view, content, 0, "graveyard", 0)
	assert_eq(str(grave.get("title", "")), "YOUR GRAVEYARD")
	assert_true(str(grave.get("subtitle", "")).contains("Destroyed"))
	var grave_entries: Array = grave.get("entries", [])
	assert_eq(grave_entries.size(), 1)
	assert_true(str(grave_entries[0]).contains("Discard Unit"))
	assert_true(str(grave_entries[0]).contains("Graveyard"))
	assert_eq(grave.get("cards", []), [4])
	assert_true(str(grave.get("note", "")).contains("1 card"))
	var proc: Dictionary = UiBoardView.pile_report(view, content, 0, "processing_zone", 0)
	assert_eq(str(proc.get("title", "")), "YOUR PROCESSED")
	var proc_entries: Array = proc.get("entries", [])
	assert_eq(proc_entries.size(), 1)
	assert_true(str(proc_entries[0]).contains("Proc Unit"))
	assert_true(str(proc_entries[0]).contains("Processed for Industry"))
	assert_eq(proc.get("cards", []), [3])
	var opp_hand: Dictionary = UiBoardView.pile_report(view, content, 1, "hand", 0)
	assert_eq(str(opp_hand.get("title", "")), "OPPONENT HAND")
	assert_true(str(opp_hand.get("note", "")).contains("hidden"))
	assert_true((opp_hand.get("entries", []) as Array).is_empty())
	var own_hand: Dictionary = UiBoardView.pile_report(view, content, 0, "hand", 0)
	assert_true(str(own_hand.get("note", "")).contains("bottom of the board"))
	var deck: Dictionary = UiBoardView.pile_report(view, content, 0, "deck", 0)
	assert_true(str(deck.get("note", "")).contains("Deck order is hidden"))
	assert_true(str(deck.get("note", "")).contains("30 cards"))
	assert_true((deck.get("entries", []) as Array).is_empty())
	var opp_grave: Dictionary = UiBoardView.pile_report(view, content, 1, "graveyard", 0)
	assert_eq(str(opp_grave.get("title", "")), "OPPONENT GRAVEYARD")
	assert_true(str(opp_grave.get("note", "")).contains("Empty"))


func test_detail_text_for_cards_leaders_doctrines_and_hidden_items() -> void:
	var view := _fake_view()
	var cards: Dictionary = UiBoardView.card_lookup(view)
	var content: Dictionary = _content()
	assert_eq(UiBoardView.detail_text({}, cards, content, 2, -1), "No match.")
	assert_true(UiBoardView.detail_text(view, cards, content, -1, -1).contains("Click a card"))
	var card_flags: Dictionary = cards["2"]
	card_flags["damage"] = 1
	var unit_text: String = UiBoardView.detail_text(view, cards, content, 2, -1)
	assert_true(unit_text.contains("Forge Unit"))
	assert_true(unit_text.contains("Unit · Industry"))
	assert_true(unit_text.contains("Cost: 1 generic + 1 Industry"))
	assert_true(unit_text.contains("P/T: 2/1"))
	assert_true(unit_text.contains("Damage: 1 (toughness 1/2)"))
	assert_true(unit_text.contains("Status: Deployed, Ready"))
	assert_true(unit_text.contains("Reliable recruit."))
	assert_true(unit_text.contains("Field Ready"))
	assert_false(unit_text.contains("ID:"))
	assert_false(unit_text.contains("Ready:"))
	assert_false(unit_text.contains("SS:"))
	assert_false(unit_text.contains("gain_life"))
	var leader_text: String = UiBoardView.detail_text(view, cards, content, 100, -1)
	assert_true(leader_text.contains("Forge Vanguard"))
	assert_true(leader_text.contains("Leader · Industry"))
	assert_true(leader_text.contains("Cost: 3 generic + 2 Industry"))
	assert_true(leader_text.contains("P/T: 4/4"))
	assert_true(leader_text.contains("Leader Zone"))
	assert_true(leader_text.contains("A proven leader on the field."))
	assert_true(leader_text.contains("Charter Mark"))
	assert_true(leader_text.contains("Static"))
	assert_false(leader_text.contains("ID:"))
	var hidden_text: String = UiBoardView.detail_text(view, cards, content, 999, -1)
	assert_eq(hidden_text, "Card is hidden or unavailable.")
	assert_false(hidden_text.contains("Secret Operation"))
	var doctrine_text: String = UiBoardView.detail_text(view, cards, content, -1, 0)
	assert_true(doctrine_text.contains("Forge Charter"))
	assert_true(doctrine_text.contains("Doctrine · Industry"))
	assert_true(doctrine_text.contains("Draw a card."))
	assert_true(doctrine_text.contains("Passive: Gain 1 Industry capacity."))
	assert_true(doctrine_text.contains("Directive Draw"))
	assert_true(doctrine_text.contains("Activated"))
	assert_true(doctrine_text.contains("Development"))
	assert_true(doctrine_text.contains("cost: 1 Industry"))
	assert_false(doctrine_text.contains("gain_resource_capacity"))
	assert_false(doctrine_text.contains("draw_cards"))
	var enemy_doctrine: String = UiBoardView.detail_text(view, cards, content, -1, 1)
	assert_true(enemy_doctrine.contains("Command Charter"))
	var v2_content: Dictionary = _content()
	var v2_doc: Dictionary = (v2_content["doctrines_by_id"] as Dictionary)["doc_ind"]
	v2_doc.erase("persistent_effect")
	v2_doc.erase("activated_ability")
	v2_doc["abilities"] = [
		{
			"kind": "triggered",
			"name": "Quiet Ledger",
			"trigger": "turn_started",
			"once_per_turn": true,
		}
	]
	var v2_doctrine_text: String = UiBoardView.detail_text(view, cards, v2_content, -1, 0)
	assert_true(v2_doctrine_text.contains("Passive: Quiet Ledger"))
	assert_true(v2_doctrine_text.contains("Triggered"))
	assert_true(v2_doctrine_text.contains("when turn starts"))
	assert_false(v2_doctrine_text.contains("Activate:"))
	var no_doctrine_view := _fake_view()
	var p0: Dictionary = no_doctrine_view["players"][0]
	p0["doctrine"] = {"id": ""}
	assert_eq(UiBoardView.detail_text(no_doctrine_view, cards, content, -1, 0), "No Doctrine selected.")
