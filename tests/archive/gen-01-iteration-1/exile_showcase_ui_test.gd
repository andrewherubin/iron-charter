extends "res://tests/framework/test_case.gd"
## Deterministic real-engine UI helper integration for showcase cards (I-51..I-54).

const UiBoardView = preload("res://src/ui/board_view.gd")
const UiMotion = preload("res://src/ui/ui_motion.gd")
const UiActionContext = preload("res://src/ui/action_context.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiDragDrop = preload("res://src/ui/drag_drop.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const CheckpointScript = preload("res://src/core/checkpoint.gd")
const UiChoiceModals = preload("res://src/ui/choice_modals.gd")


class PileModalHost:
	extends RefCounted
	var _view: Dictionary = {}
	var _content: Dictionary = {}
	var _view_cards: Dictionary = {}
	var _human_seat: int = 0
	var _busy: bool = false
	var _engine = null
	var _modal_kind: String = ""
	var _modal_title: String = ""
	var _modal_body: VBoxContainer = VBoxContainer.new()
	var _closed: bool = false
	var _submitted: Array = []

	func _open_modal(kind: String, title: String, _closable: bool) -> void:
		_modal_kind = kind
		_modal_title = title
		for child in _modal_body.get_children():
			_modal_body.remove_child(child)
			child.queue_free()

	func _close_modal() -> void:
		_closed = true

	func _card_def_for(_card: Dictionary) -> Dictionary:
		return {}

	func _submit_human_action(action: Dictionary) -> void:
		_submitted.append(action)

	func _on_modal_action_pressed(action: Dictionary) -> void:
		_submitted.append(action)


func _find_buttons(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Button:
			out.append(child)
		out.append_array(_find_buttons(child))
	return out


func _showcase_content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "Gen-1 content should load")
	return content


func _runtime_card(content: Dictionary, card_id: String) -> Dictionary:
	var cards_by_id: Dictionary = content.get("cards_by_id", {})
	var keywords_by_id: Dictionary = content.get("keywords_by_id", {})
	return ContentRuntimeScript.card_def_to_runtime(cards_by_id[card_id], keywords_by_id)


func _unit_runtime(card_id: String, name: String, faction: String, power: int = 2, toughness: int = 2) -> Dictionary:
	return {
		"card_id": card_id,
		"name": name,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


func _filler_units(card_id: String, faction: String, count: int = 20) -> Array:
	var deck: Array = []
	for i in range(count):
		deck.append(_unit_runtime("%s_%d" % [card_id, i], "Filler %d" % i, faction, 1, 1))
	return deck


func _create_showcase_engine(content: Dictionary, p1_faction: String = "government", p2_faction: String = "military"):
	var config := {
		"match_id": "ui_showcase",
		"seed": 17,
		"first_player_seat": 0,
		"token_defs": ContentRuntimeScript.token_defs_to_runtime(content.get("tokens", [])),
		"players":
		[
			{
				"name": "You",
				"primary_faction": p1_faction,
				"deck_config": _filler_units("p1_fill", p1_faction),
			},
			{
				"name": "AI",
				"primary_faction": p2_faction,
				"deck_config": _filler_units("p2_fill", p2_faction),
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_eq(engine.state.phase, 0, "new match starts in setup")
	return engine


func _submit(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": action_type,
				"payload": payload,
			}
		)
	)


func _to_development(engine) -> void:
	assert_true(_submit(engine, 0, "start_match").get("ok", false))
	assert_true(_submit(engine, 0, "end_phase").get("ok", false))
	assert_true(_submit(engine, 0, "end_phase").get("ok", false))
	assert_eq(engine.state.phase, 3, "P1 should be in Development")


func _grant_all_resources(engine, seat: int, amount: int = 9) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	var resources: Dictionary = player["resources"]
	for key in resources.keys():
		resources[key] = {"capacity": amount, "available": amount}


func _inject_hand(engine, seat: int, runtime: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "hand")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["hand"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "hand"
	card["face_up"] = false
	return iid


func _inject_battlefield(engine, seat: int, runtime: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


func _inject_zone(engine, seat: int, zone_name: String, runtime: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, zone_name)
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"][zone_name].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = zone_name
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	if zone_name == "processing_zone":
		card["processed_faction"] = str(runtime.get("factions", ["industry"])[0])
	return iid


func _submit_ui_action(engine, action: Dictionary) -> Dictionary:
	var copy: Dictionary = action.duplicate(true)
	copy["action_id"] = int(engine.state.next_action_id)
	return engine.submit_action(copy)


func _drain_pending(engine, max_steps: int = 30) -> void:
	for _i in range(max_steps):
		var view: Dictionary = engine.get_player_view(0)
		var raw_pending = view.get("pending_decision", {})
		var pending: Dictionary = raw_pending if raw_pending is Dictionary else {}
		if pending.is_empty():
			return
		var pending_type := str(pending.get("type", ""))
		if pending_type not in ["operation_trigger", "ability_trigger", "trigger_order"]:
			return
		if int(pending.get("seat", 0)) != 0:
			return
		var choices: Array = []
		for raw in LegalActionsScript.list_legal_actions(engine):
			var candidate: Dictionary = raw
			if int(candidate.get("actor", -1)) != 0:
				continue
			if (
				str(candidate.get("type", ""))
				in ["resolve_trigger", "resolve_operation", "decline_operation", "order_triggers"]
			):
				choices.append(candidate)
		if choices.is_empty():
			return
		var chosen: Dictionary = choices[0]
		var submitted := _submit(engine, 0, str(chosen.get("type", "")), chosen.get("payload", {}))
		assert_true(submitted.get("ok", false), "pending showcase trigger should resolve: %s" % str(submitted))


func _plan_kinds(events: Array) -> Array:
	var out: Array = []
	for spec in UiMotion.plan_feedback(events, 0):
		out.append(str((spec as Dictionary).get("kind", "")))
	return out


func test_real_engine_writ_of_exile_target_selection_exile_report_and_return() -> void:
	var content := _showcase_content()
	var engine = _create_showcase_engine(content)
	_to_development(engine)
	_grant_all_resources(engine, 0)
	var writ_id := _inject_hand(engine, 0, _runtime_card(content, "gov_card_11"))
	var enemy_unit := _inject_battlefield(engine, 1, _unit_runtime("enemy_victim", "Enemy Victim", "military"))
	var own_exiled := _inject_zone(engine, 0, "exile", _unit_runtime("own_exiled", "Own Exiled", "government"))
	var view: Dictionary = engine.get_player_view(0)
	var cards: Dictionary = UiBoardView.card_lookup(view)
	assert_true(cards.has(str(own_exiled)), "own exiled card appears in lookup")
	var own_exile_report := UiBoardView.pile_report(view, content, 0, "exile", 0)
	assert_eq(str(own_exile_report.get("title", "")), "YOUR EXILE")
	assert_eq(own_exile_report.get("cards", []), [own_exiled])
	var legal: Array = UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(engine), 0)
	var source_actions := UiActionContext.source_actions_for_card(legal, view, cards, writ_id)
	assert_eq(source_actions.size(), 1, "Writ of Exile should have a legal directive action")
	var action: Dictionary = source_actions[0]
	var payload: Dictionary = action.get("payload", {})
	assert_eq(int(((payload.get("targets", []) as Array)[0] as Dictionary).get("instance_id", -1)), enemy_unit)
	var label := UiActionContext.friendly_label(action, cards, content, view)
	assert_true(label.contains("Play Directive Writ of Exile"))
	assert_true(label.contains("Enemy Victim"))
	assert_eq(UiActionContext.actions_targeting_card(legal, enemy_unit).size(), 1)
	assert_eq(
		str((UiActionContext.direct_target_action(legal, enemy_unit) as Dictionary).get("type", "")), "play_directive"
	)
	var drop_payload := UiDragDrop.card_payload(cards[str(writ_id)] as Dictionary, {}, writ_id, 0, "player")
	var target := UiDragDrop.card_target(enemy_unit, cards, 0)
	var resolved := UiDragDrop.resolve_drop(legal, view, cards, content, drop_payload, target)
	assert_true(resolved.get("ok", false), "dragging Writ onto the enemy permanent should resolve")
	var submit := _submit_ui_action(engine, resolved["action"] as Dictionary)
	assert_true(submit.get("ok", false), "resolved Writ action should submit: %s" % str(submit))
	var after: Dictionary = engine.get_player_view(0)
	var opponent_after: Dictionary = after["players"][1]
	assert_eq(int((opponent_after["zones"]["exile"] as Dictionary)["count"]), 1)
	assert_eq(int(after["you"]["zone_counts"]["exile"]), 0)
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(own_exiled), "own exile returned to hand")
	assert_true(engine.state.get_player(1)["zones"]["exile"].has(enemy_unit), "target exiled to owner")
	var after_cards := UiBoardView.card_lookup(after)
	assert_true(after_cards.has(str(enemy_unit)), "exiled enemy card is public in lookup")
	var opp_report := UiBoardView.pile_report(after, content, 1, "exile", 0)
	assert_eq(str(opp_report.get("title", "")), "OPPONENT EXILE")
	var opp_entries: Array = opp_report.get("entries", [])
	assert_eq(opp_entries.size(), 1)
	assert_true(str(opp_entries[0]).contains("Enemy Victim"))
	assert_true(str(opp_entries[0]).contains("Exiled"))
	var events: Array = submit.get("events", [])
	var kinds := _plan_kinds(events)
	assert_true(kinds.has("exile"), "card_exiled should produce exile motion feedback")
	assert_true(kinds.has("return_from_exile"), "card_returned_from_exile should produce return feedback")


func test_real_engine_blink_and_bunker_abilities_use_target_helpers() -> void:
	var content := _showcase_content()
	var engine = _create_showcase_engine(content)
	_to_development(engine)
	_grant_all_resources(engine, 0)
	var blink_id := _inject_hand(engine, 0, _runtime_card(content, "mil_card_11"))
	var friendly := _inject_battlefield(engine, 0, _unit_runtime("friendly", "Friendly Unit", "government"))
	_inject_battlefield(engine, 1, _unit_runtime("enemy", "Enemy Unit", "military"))
	var view: Dictionary = engine.get_player_view(0)
	var cards := UiBoardView.card_lookup(view)
	var legal: Array = UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(engine), 0)
	var actions := UiActionContext.source_actions_for_card(legal, view, cards, blink_id)
	assert_eq(actions.size(), 1, "Withdraw and Fire should have one legal blink target action")
	var blink_action: Dictionary = actions[0]
	var blink_label := UiActionContext.friendly_label(blink_action, cards, content, view)
	assert_true(blink_label.contains("Withdraw and Fire"))
	assert_true(blink_label.contains("Friendly Unit"))
	var blink_payload := UiDragDrop.card_payload(cards[str(blink_id)] as Dictionary, {}, blink_id, 0, "player")
	var blink_resolved := UiDragDrop.resolve_drop(
		legal, view, cards, content, blink_payload, UiDragDrop.card_target(friendly, cards, 0)
	)
	assert_true(blink_resolved.get("ok", false), "dragging blink directive onto a friendly unit should resolve")
	var blink_submit := _submit_ui_action(engine, blink_resolved["action"] as Dictionary)
	assert_true(blink_submit.get("ok", false), "blink action should submit: %s" % str(blink_submit))
	var friendly_card: Dictionary = engine.state.card_instances[str(friendly)]
	assert_eq(str(friendly_card.get("zone", "")), "battlefield")
	assert_true(bool(friendly_card.get("summoning_sick", false)), "blink returns with summoning sickness")
	var blink_kinds := _plan_kinds(blink_submit.get("events", []))
	assert_true(blink_kinds.has("exile"))
	assert_true(blink_kinds.has("return_from_exile"))

	# Continuity Bunker: friendly_permanent target selection + exile_on_death event.
	var bunker_id := _inject_battlefield(engine, 0, _runtime_card(content, "gov_card_12"))
	var wardee := _inject_battlefield(engine, 0, _unit_runtime("wardee", "Wardee", "government"))
	var view2: Dictionary = engine.get_player_view(0)
	var cards2 := UiBoardView.card_lookup(view2)
	var legal2: Array = UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(engine), 0)
	var bunker_actions := UiActionContext.source_actions_for_card(legal2, view2, cards2, bunker_id)
	var ward_target_actions: Array = []
	for raw in bunker_actions:
		var a: Dictionary = raw
		if str(a.get("type", "")) != "activate_ability":
			continue
		var targets = (a.get("payload", {}) as Dictionary).get("targets", [])
		if targets is Array and not targets.is_empty():
			if int((targets[0] as Dictionary).get("instance_id", -1)) == wardee:
				ward_target_actions.append(a)
	assert_eq(ward_target_actions.size(), 1, "Bunker activation should be able to target a friendly permanent")
	var bunker_label := UiActionContext.friendly_label(ward_target_actions[0] as Dictionary, cards2, content, view2)
	assert_true(bunker_label.contains("Continuity Bunker"))
	assert_true(bunker_label.contains("Wardee"))
	var bunker_payload := UiDragDrop.card_payload(cards2[str(bunker_id)] as Dictionary, {}, bunker_id, 0, "player")
	var bunker_resolved := UiDragDrop.resolve_drop(
		legal2, view2, cards2, content, bunker_payload, UiDragDrop.card_target(wardee, cards2, 0)
	)
	assert_true(bunker_resolved.get("ok", false), "Bunker ability drop onto a friendly permanent should resolve")
	var bunker_submit := _submit_ui_action(engine, bunker_resolved["action"] as Dictionary)
	assert_true(bunker_submit.get("ok", false), "Bunker activation should submit: %s" % str(bunker_submit))
	assert_true(_plan_kinds(bunker_submit.get("events", [])).has("exile_on_death"))


func test_real_engine_bone_broker_and_reclamation_works_targets() -> void:
	var content := _showcase_content()
	var engine = _create_showcase_engine(content, "underworld", "industry")
	_to_development(engine)
	_grant_all_resources(engine, 0)
	var broker_id := _inject_battlefield(engine, 0, _runtime_card(content, "und_card_11"))
	var other_unit := _inject_battlefield(engine, 0, _unit_runtime("other", "Other Unit", "underworld"))
	var view: Dictionary = engine.get_player_view(0)
	var cards := UiBoardView.card_lookup(view)
	var legal: Array = UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(engine), 0)
	var broker_actions := UiActionContext.source_actions_for_card(legal, view, cards, broker_id)
	var sacrifice_actions: Array = []
	for raw in broker_actions:
		var a: Dictionary = raw
		if str(a.get("type", "")) != "activate_ability":
			continue
		var targets = (a.get("payload", {}) as Dictionary).get("targets", [])
		if targets is Array and not targets.is_empty():
			if int((targets[0] as Dictionary).get("instance_id", -1)) == other_unit:
				sacrifice_actions.append(a)
	assert_eq(
		sacrifice_actions.size(), 1, "Bone Broker should offer its sacrifice ability for another friendly permanent"
	)
	assert_true(
		UiActionContext.friendly_label(sacrifice_actions[0] as Dictionary, cards, content, view).contains("Other Unit")
	)
	assert_true(
		UiActionContext.actions_targeting_card(legal, other_unit).size() >= 1,
		"target helper should expose friendly-permanent sacrifice targets"
	)
	var broker_payload := UiDragDrop.card_payload(cards[str(broker_id)] as Dictionary, {}, broker_id, 0, "player")
	var broker_resolved := UiDragDrop.resolve_drop(
		legal, view, cards, content, broker_payload, UiDragDrop.card_target(other_unit, cards, 0)
	)
	assert_true(broker_resolved.get("ok", false), "dragging Bone Broker onto another friendly permanent should resolve")
	var broker_submit := _submit_ui_action(engine, broker_resolved["action"] as Dictionary)
	assert_true(broker_submit.get("ok", false), "Bone Broker activation should submit: %s" % str(broker_submit))
	assert_true(engine.state.get_player(0)["zones"]["graveyard"].has(other_unit))
	assert_true(_plan_kinds(broker_submit.get("events", [])).has("sacrificed"))
	var after_broker: Dictionary = engine.get_player_view(0)
	if not (after_broker.get("pending_decision", {}) as Dictionary).is_empty():
		var pending_lines := UiBoardView.pending_lines(
			after_broker.get("pending_decision", {}) as Dictionary, after_broker, 0
		)
		assert_true("\n".join(pending_lines).contains("Bone Broker"))
	_drain_pending(engine)
	assert_true((engine.get_player_view(0).get("pending_decision", {}) as Dictionary).is_empty())
	# Reclamation Works: any_processed targets from two piles through pile drop routing.
	var works_id := _inject_battlefield(engine, 0, _runtime_card(content, "ind_card_11"))
	_grant_all_resources(engine, 0)
	_grant_all_resources(engine, 1)
	var own_processed := _inject_zone(
		engine, 0, "processing_zone", _unit_runtime("own_proc", "Own Processed", "industry")
	)
	var enemy_processed := _inject_zone(
		engine, 1, "processing_zone", _unit_runtime("enemy_proc", "Enemy Processed", "industry")
	)
	var view3: Dictionary = engine.get_player_view(0)
	var cards3 := UiBoardView.card_lookup(view3)
	assert_true(cards3.has(str(own_processed)))
	assert_true(cards3.has(str(enemy_processed)))
	var legal3: Array = UiActionView.actions_for_actor(LegalActionsScript.list_legal_actions(engine), 0)
	var works_actions: Array = []
	for raw in legal3:
		var a: Dictionary = raw
		if (
			str(a.get("type", "")) == "activate_ability"
			and int((a.get("payload", {}) as Dictionary).get("instance_id", -1)) == works_id
		):
			works_actions.append(a)
	assert_eq(works_actions.size(), 2, "Reclamation Works should offer one any_processed target per processed card")
	var works_target_ids: Array = []
	for raw in works_actions:
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		var targets = payload.get("targets", [])
		if targets is Array and not targets.is_empty():
			works_target_ids.append(int((targets[0] as Dictionary).get("instance_id", -1)))
	works_target_ids.sort()
	assert_eq(works_target_ids, [own_processed, enemy_processed].duplicate())
	assert_true(UiActionContext.actions_targeting_card(legal3, enemy_processed).size() == 1)
	assert_true(UiActionContext.targetable_card_ids(legal3).has(enemy_processed))
	var works_payload := UiDragDrop.card_payload(cards3[str(works_id)] as Dictionary, {}, works_id, 0, "player")
	var pile_target := UiDragDrop.zone_target("opponent_processing_zone", view3, 0)
	var works_resolved := UiDragDrop.resolve_drop(legal3, view3, cards3, content, works_payload, pile_target)
	assert_true(works_resolved.get("ok", false), "Reclamation Works drop onto opponent Processed should resolve")
	var works_submit := _submit_ui_action(engine, works_resolved["action"] as Dictionary)
	assert_true(works_submit.get("ok", false), "Reclamation Works activation should submit: %s" % str(works_submit))
	assert_true(engine.state.get_player(0)["zones"]["hand"].has(own_processed), "own processed card reclaimed to hand")
	assert_true(
		engine.state.get_player(1)["zones"]["hand"].has(enemy_processed), "enemy processed card moved to owner hand"
	)
	var works_kinds := _plan_kinds(works_submit.get("events", []))
	assert_true(works_kinds.has("reclaimed"))
	assert_true(works_kinds.has("resource_capacity_lost"))
	# Drive any pending trigger decisions (e.g., Reclamation Works' own draw trigger).
	_drain_pending(engine)
	assert_true((engine.get_player_view(0).get("pending_decision", {}) as Dictionary).is_empty())


func test_real_engine_probate_executor_graveyard_trigger_ui_state() -> void:
	var content := _showcase_content()
	var engine = _create_showcase_engine(content, "commerce", "military")
	_to_development(engine)
	var probate_id := _inject_zone(engine, 0, "graveyard", _runtime_card(content, "com_card_11"))
	var doomed := _inject_battlefield(engine, 0, _unit_runtime("doomed", "Doomed Unit", "commerce"))
	var events: Array = []
	assert_true(
		CheckpointScript.destroy_nonleader(engine, engine.state.get_player(0), doomed, events),
		"destroy helper should move the unit to the graveyard"
	)
	var hand_before: int = (engine.state.get_player(0)["zones"]["hand"] as Array).size()
	engine._run_checkpoint(events)
	var view: Dictionary = engine.get_player_view(0)
	var cards := UiBoardView.card_lookup(view)
	assert_true(cards.has(str(probate_id)), "graveyard-source card stays visible in lookup")
	var graveyard_report := UiBoardView.pile_report(view, content, 0, "graveyard", 0)
	assert_true((graveyard_report.get("cards", []) as Array).has(doomed))
	var detail := UiBoardView.detail_text(view, cards, content, probate_id, -1)
	assert_true(detail.contains("Probate Executor"))
	assert_true(detail.contains("While in Graveyard"))
	assert_true(detail.contains("when a card enters a Graveyard"))
	assert_true(
		events.any(
			func(ev): return ev is Dictionary and str((ev as Dictionary).get("type", "")) == "card_entered_graveyard"
		),
		"destroying a card should emit card_entered_graveyard"
	)
	var resolved: Array = []
	for raw_event in events:
		if (
			raw_event is Dictionary
			and str((raw_event as Dictionary).get("type", "")) == "ability_trigger_resolved"
			and (
				int(((raw_event as Dictionary).get("payload", {}) as Dictionary).get("source_instance_id", -1))
				== probate_id
			)
		):
			resolved.append(raw_event)
	assert_eq(resolved.size(), 1, "Probate Executor's graveyard trigger should resolve from the Graveyard")
	var resolved_payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_eq(str(resolved_payload.get("source_zone", "")), "graveyard")
	var hand_after: int = (engine.state.get_player(0)["zones"]["hand"] as Array).size()
	assert_eq(hand_after, hand_before + 1, "Probate Executor draws a card from its graveyard trigger")
	var pending: Dictionary = {
		"type": "ability_trigger",
		"seat": 0,
		"source_instance_id": probate_id,
		"ability_index": 0,
		"trigger": "card_entered_graveyard",
		"source_zone": "graveyard",
	}
	var lines := UiBoardView.pending_lines(pending, view, 0)
	var joined := "\n".join(lines)
	assert_true(joined.contains("Probate Executor"))
	assert_true(joined.contains("Estate Claims"))
	assert_true(joined.contains("a card enters a Graveyard"))
	assert_true(joined.contains("You decide"))
	# The pending decision would be a decision modal choice if targets/options existed.
	var resolve_action := {"actor": 0, "type": "resolve_trigger", "payload": {"targets": []}}
	assert_eq(UiActionContext.friendly_label(resolve_action, cards, content, view), "Resolve Trigger")


func test_exile_pile_modal_target_button_and_multi_action_menu() -> void:
	var exiled := {
		"instance_id": 202,
		"card_id": "mil_card_03",
		"name": "Captured Raider",
		"kind": "unit",
		"zone": "exile",
		"owner_seat": 1,
		"controller_seat": 1,
		"face_up": true,
	}
	var p0 := {"seat": 0, "name": "You", "zones": {"exile": {"count": 0, "cards": []}}}
	var p1 := {"seat": 1, "name": "AI", "zones": {"exile": {"count": 1, "cards": [exiled]}}}
	var view := {
		"viewer_seat": 0,
		"active_seat": 0,
		"phase": 3,
		"pending_decision": {},
		"game_over": false,
		"human_seat": 0,
		"players": [p0, p1],
		"you": p0
	}
	var content := {"cards_by_id": {"mil_card_03": {"name": "Captured Raider", "type": "unit"}}}
	var host := PileModalHost.new()
	host._view = view
	host._content = content
	host._view_cards = UiBoardView.card_lookup(view)
	host._engine = RefCounted.new()
	var action := {
		"actor": 0,
		"type": "play_directive",
		"payload": {"instance_id": 10, "payment": {}, "targets": [{"instance_id": 202}]},
	}
	UiChoiceModals.open_pile_modal(host, 1, "exile", func(): return [action])
	assert_eq(host._modal_kind, "pile")
	assert_eq(host._modal_title, "OPPONENT EXILE")
	assert_false(host._closed)
	var select_buttons: Array = []
	for button in _find_buttons(host._modal_body):
		if str((button as Button).text) == "Select Target":
			select_buttons.append(button)
	assert_eq(select_buttons.size(), 1, "targetable exiled card should show Select Target")
	assert_true((select_buttons[0] as Button).tooltip_text.contains("Captured Raider"))
	(select_buttons[0] as Button).pressed.emit()
	assert_true(host._closed, "single target action closes pile modal and submits")
	assert_eq(host._submitted.size(), 1)
	assert_eq(
		int(((host._submitted[0] as Dictionary)["payload"] as Dictionary).get("targets", [])[0]["instance_id"]), 202
	)
	# Multiple actions targeting the same exiled card open a choice menu instead.
	var second := {
		"actor": 0,
		"type": "activate_ability",
		"payload": {"instance_id": 20, "ability_index": 0, "payment": {}, "targets": [{"instance_id": 202}]},
	}
	var host2 := PileModalHost.new()
	host2._view = view
	host2._content = content
	host2._view_cards = UiBoardView.card_lookup(view)
	host2._engine = RefCounted.new()
	UiChoiceModals.open_pile_modal(host2, 1, "exile", func(): return [action, second])
	var buttons2 := _find_buttons(host2._modal_body)
	var select2: Array = []
	for button in buttons2:
		if str((button as Button).text) == "Select Target":
			select2.append(button)
	assert_eq(select2.size(), 1)
	(select2[0] as Button).pressed.emit()
	assert_false(host2._closed, "ambiguous target actions open a target menu")
	assert_eq(host2._modal_kind, "card_menu")
	assert_true(host2._modal_title.begins_with("CHOOSE TARGET"))
	var menu_buttons: Array = _find_buttons(host2._modal_body)
	var action_buttons: Array = []
	for button in menu_buttons:
		if str((button as Button).text) != "Select Target":
			action_buttons.append(button)
	assert_true(action_buttons.size() >= 2, "target menu should list each legal targeting action")
	(action_buttons[1] as Button).pressed.emit()
	assert_eq(host2._submitted.size(), 1)
	assert_eq(str((host2._submitted[0] as Dictionary).get("type", "")), "activate_ability")
	host._modal_body.free()
	host2._modal_body.free()
