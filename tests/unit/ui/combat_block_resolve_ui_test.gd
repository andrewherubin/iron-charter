extends "res://tests/framework/test_case.gd"
## Regression coverage for the block-submission -> Resolve Combat handoff through
## legal actions, engine events, and Arena UI state (no stale class-cache workaround).

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const UiArenaView = preload("res://src/ui/arena_view.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const UiActionView = preload("res://src/ui/action_view.gd")
const UiMotion = preload("res://src/ui/ui_motion.gd")
const CombatUI = preload("res://src/ui/combat_ui.gd")


func _filler_deck(prefix: String, faction: String) -> Array:
	var cards: Array = []
	for i in range(12):
		(
			cards
			. append(
				{
					"card_id": "%s_filler_%d" % [prefix, i],
					"name": "%s Filler %d" % [prefix.capitalize(), i],
					"kind": "unit",
					"factions": [faction],
					"cost": {"generic": 1, "pips": {}},
					"power": 1,
					"toughness": 1,
					"abilities": [],
				}
			)
		)
	return cards


func _config(extra: Dictionary = {}) -> Dictionary:
	var config := {
		"match_id": "ui_block_resolve",
		"seed": 9,
		"first_player_seat": 0,
		"rules_mode": "reset",
		"starting_life": 24,
		"second_player_bonus_capacity_turns": 0,
		"second_player_first_turn_extra_draw": 0,
		"players":
		[
			{"name": "You", "primary_faction": "industry", "deck_config": _filler_deck("ind", "industry")},
			{"name": "AI", "primary_faction": "military", "deck_config": _filler_deck("mil", "military")},
		],
	}
	for key in extra.keys():
		config[key] = extra[key]
	return config


func _started(extra: Dictionary = {}):
	var engine = GameEngineScript.create_match(_config(extra))
	var res = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "start_match", "payload": {}}
	)
	assert_true(res.get("ok", false), "start_match succeeds: %s" % str(res))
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


func _with_id(engine, action: Dictionary) -> Dictionary:
	var out: Dictionary = action.duplicate(true)
	out["action_id"] = int(engine.state.next_action_id)
	return out


func _advance_to_phase(engine, target_phase: int) -> void:
	var guard := 0
	while int(engine.state.phase) < target_phase and guard < 10 and not engine.state.game_over:
		var res := _submit(engine, int(engine.state.active_seat), "end_phase", {})
		assert_true(res.get("ok", false), "end_phase advances to phase %d: %s" % [target_phase, str(res)])
		guard += 1
	assert_eq(int(engine.state.phase), target_phase, "reached phase %d" % target_phase)


func _inject_unit(engine, seat: int, iid: int, power: int, toughness: int, faction: String) -> void:
	var def := {
		"card_id": "ui_unit_%d" % iid,
		"name": "UI Unit %d" % iid,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
		"instance_id": iid,
	}
	var created := int(engine._create_card_instance(seat, def, "battlefield"))
	var card: Dictionary = engine.state.card_instances[str(created)]
	engine.state.card_instances.erase(str(created))
	card["instance_id"] = iid
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	engine.state.card_instances[str(iid)] = card
	(engine.state.get_player(seat)["zones"]["battlefield"] as Array).append(iid)


func _legal_for(engine, seat: int) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and int((raw as Dictionary).get("actor", -1)) == seat:
			out.append(raw)
	return out


func _find_action(engine, seat: int, action_type: String) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if (
			raw is Dictionary
			and int((raw as Dictionary).get("actor", -1)) == seat
			and str((raw as Dictionary).get("type", "")) == action_type
		):
			return raw
	return {}


func _find_block_action(engine, seat: int, blocker_id: int, attacker_id: int) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if int(action.get("actor", -1)) != seat or str(action.get("type", "")) != "assign_blockers":
			continue
		var raw_payload = action.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		for raw_assignment in payload.get("assignments", []):
			if not (raw_assignment is Dictionary):
				continue
			var assignment: Dictionary = raw_assignment
			if (
				int(assignment.get("blocker_instance_id", -1)) == blocker_id
				and int(assignment.get("attacker_instance_id", -1)) == attacker_id
			):
				return action
	return {}


func _event_types(events: Array) -> Array[String]:
	var out: Array[String] = []
	for raw in events:
		if raw is Dictionary:
			out.append(str((raw as Dictionary).get("type", "")))
	return out


func _plan_has_block(plan: Array[Dictionary], blocker_id: int, attacker_id: int) -> bool:
	for raw_spec in plan:
		var spec: Dictionary = raw_spec
		if (
			str(spec.get("kind", "")) == "block"
			and int(spec.get("blocker_id", -1)) == blocker_id
			and int(spec.get("attacker_id", -1)) == attacker_id
		):
			return true
	return false


func _primary_button(arena, label: String) -> Button:
	for child in arena._primary_box.get_children():
		if child is Button and (child as Button).text == label:
			return child as Button
	return null


func test_human_attacker_resolves_combat_after_ai_block_through_combat_button() -> void:
	var engine = _started()
	_advance_to_phase(engine, GameStateScript.Phase.COMBAT)
	assert_eq(int(engine.state.active_seat), 0)
	_inject_unit(engine, 0, 900, 2, 2, "industry")
	_inject_unit(engine, 1, 910, 1, 2, "military")
	var declare := _find_action(engine, 0, "declare_attackers")
	assert_false(declare.is_empty(), "ready human unit offers declare_attackers")
	var declare_res := engine.submit_action(
		_with_id(engine, declare).merged({"payload": {"attackers": [{"instance_id": 900, "target_seat": 1}]}}, true)
	)
	assert_true(declare_res.get("ok", false), "attack declaration succeeds: %s" % str(declare_res))
	assert_eq(str(engine.state.pending_decision.get("step", "")), "blocks")
	assert_eq(str(engine.state.pending_decision.get("pending_defenders", [])), "[1]")
	var block := _find_block_action(engine, 1, 910, 900)
	assert_false(block.is_empty(), "AI defender has legal assign_blockers action")
	var block_res := engine.submit_action(_with_id(engine, block))
	assert_true(block_res.get("ok", false), "block submission succeeds: %s" % str(block_res))
	var block_events: Array = block_res.get("events", [])
	var block_plan := UiMotion.plan_feedback(block_events, 0)
	assert_true(_plan_has_block(block_plan, 910, 900), "block reveal produces UI feedback cue")
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve")
	assert_eq(int(engine.state.pending_decision.get("attacker_seat", -1)), 0)
	var human_view: Dictionary = engine.get_player_view(0)
	assert_true(not bool(human_view.get("game_over", false)))
	assert_eq(str((human_view.get("pending_decision", {}) as Dictionary).get("step", "")), "resolve")
	assert_true(UiActionView.can_seat_act_for_view(human_view, 0), "human attacker decides resolve combat")
	var human_legal := _legal_for(engine, 0)
	var resolve_action := _find_action(engine, 0, "resolve_combat")
	assert_false(resolve_action.is_empty(), "legal actions expose resolve_combat after block submission")
	var cards := UiBoardView.card_lookup(human_view)
	var arena := UiArenaView.new()
	arena.update_view(human_view, cards, {}, 0, -1, -1, human_legal, {}, {}, false)
	assert_true(arena._center_status.text.contains("Resolve Combat"), "center bar guides Resolve Combat")
	var resolve_button := _primary_button(arena, "Resolve Combat")
	assert_true(resolve_button != null, "Resolve Combat primary button appears and is clickable")
	var emitted: Array = []
	arena.action_dropped.connect(func(action): emitted.append(action))
	resolve_button.pressed.emit()
	assert_eq(emitted.size(), 1, "Resolve Combat button emits the legal action")
	var clicked_action: Dictionary = emitted[0]
	assert_eq(str(clicked_action.get("type", "")), "resolve_combat")
	var resolve_res := engine.submit_action(_with_id(engine, clicked_action))
	assert_true(resolve_res.get("ok", false), "resolve_combat succeeds after blocks: %s" % str(resolve_res))
	assert_true(engine.state.pending_decision.is_empty(), "pending combat decision clears")
	assert_true(engine.state.deferred_combat.is_empty(), "deferred combat clears")
	var resolve_events: Array = resolve_res.get("events", [])
	var event_types := _event_types(resolve_events)
	assert_true(event_types.has("combat_resolved"), "combat_resolved event emitted")
	assert_true(event_types.has("damage_dealt"), "combat damage events emitted")
	assert_eq(int(engine.state.get_player(1)["life"]), 24, "blocked attacker deals no damage to defender")
	assert_eq(str(engine.state.card_instances["910"].get("zone", "")), "graveyard", "2/2 blocker dies to 2 damage")
	assert_eq(int(engine.state.card_instances["900"].get("damage", 0)), 1, "blocker dealt 1 damage to attacker")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.COMBAT, "combat resolves into the same combat phase")
	var after_view: Dictionary = engine.get_player_view(0)
	var after_legal := _legal_for(engine, 0)
	arena.update_view(after_view, UiBoardView.card_lookup(after_view), {}, 0, -1, -1, after_legal, {}, {}, false)
	assert_true(arena._primary_box.get_child_count() > 0, "post-resolve controls are available")
	var end_res := _submit(engine, 0, "end_phase", {})
	assert_true(end_res.get("ok", false), "turn continues after combat resolution")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	arena.free()


func test_human_defender_block_submission_hands_off_to_ai_resolve_without_stall() -> void:
	var engine = _started()
	var guard := 0
	while (
		guard < 10
		and not (int(engine.state.active_seat) == 1 and int(engine.state.phase) == GameStateScript.Phase.START)
	):
		var pass_res := _submit(engine, int(engine.state.active_seat), "end_phase", {})
		assert_true(pass_res.get("ok", false), "pass turn to AI seat: %s" % str(pass_res))
		guard += 1
	assert_eq(int(engine.state.active_seat), 1, "AI seat is active")
	_advance_to_phase(engine, GameStateScript.Phase.COMBAT)
	_inject_unit(engine, 1, 920, 3, 3, "military")
	_inject_unit(engine, 0, 910, 1, 2, "industry")
	var declare := _find_action(engine, 1, "declare_attackers")
	assert_false(declare.is_empty(), "AI attacker has declare_attackers")
	var declare_res := engine.submit_action(
		_with_id(engine, declare).merged({"payload": {"attackers": [{"instance_id": 920, "target_seat": 0}]}}, true)
	)
	assert_true(declare_res.get("ok", false), "AI attack declaration succeeds: %s" % str(declare_res))
	assert_eq(str(engine.state.pending_decision.get("step", "")), "blocks")
	assert_eq(str(engine.state.pending_decision.get("pending_defenders", [])), "[0]")
	var block_view: Dictionary = engine.get_player_view(0)
	assert_true(UiActionView.can_seat_act_for_view(block_view, 0), "human defender decides blocks")
	var block := _find_block_action(engine, 0, 910, 920)
	assert_false(block.is_empty(), "human defender has legal assign_blockers action")
	var block_res := engine.submit_action(_with_id(engine, block))
	assert_true(block_res.get("ok", false), "human block submission succeeds: %s" % str(block_res))
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve")
	assert_eq(int(engine.state.pending_decision.get("attacker_seat", -1)), 1)
	var event_types := _event_types(block_res.get("events", []))
	assert_true(event_types.has("blockers_assigned"), "single-defender block reveals immediately")
	assert_true(_plan_has_block(UiMotion.plan_feedback(block_res.get("events", []), 0), 910, 920))
	var waiting_view: Dictionary = engine.get_player_view(0)
	var cards := UiBoardView.card_lookup(waiting_view)
	assert_false(UiActionView.can_seat_act_for_view(waiting_view, 0), "defender waits for attacker resolve")
	var waiting_status := CombatUI.combat_status(waiting_view, cards, 0, {})
	assert_false(bool(waiting_status.get("active", true)))
	assert_true(str(waiting_status.get("text", "")).contains("Waiting for combat to resolve"))
	var human_legal := _legal_for(engine, 0)
	var arena := UiArenaView.new()
	arena.update_view(waiting_view, cards, {}, 0, -1, -1, human_legal, {}, {}, false)
	assert_true(arena._center_status.text.contains("Waiting for combat to resolve"))
	assert_eq(arena._primary_box.get_child_count(), 0, "defender gets no Resolve Combat button")
	var ai_resolve := _find_action(engine, 1, "resolve_combat")
	assert_false(ai_resolve.is_empty(), "attacker AI has legal resolve_combat after blocks reveal")
	var resolve_res := engine.submit_action(_with_id(engine, ai_resolve))
	assert_true(resolve_res.get("ok", false), "AI resolves combat after human block: %s" % str(resolve_res))
	assert_true(engine.state.pending_decision.is_empty(), "pending decision clears after resolve")
	var resolve_types := _event_types(resolve_res.get("events", []))
	assert_true(resolve_types.has("combat_resolved"))
	assert_eq(int(engine.state.get_player(0)["life"]), 24, "blocked attacker deals no damage to human")
	assert_eq(str(engine.state.card_instances["910"].get("zone", "")), "graveyard", "human blocker destroyed")
	assert_eq(int(engine.state.card_instances["920"].get("damage", 0)), 1, "attacker took 1 from blocker")
	var after_view: Dictionary = engine.get_player_view(0)
	arena.update_view(
		after_view, UiBoardView.card_lookup(after_view), {}, 0, -1, -1, _legal_for(engine, 0), {}, {}, false
	)
	var end_res := _submit(engine, 1, "end_phase", {})
	assert_true(end_res.get("ok", false), "AI can leave combat after resolution")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	arena.free()
