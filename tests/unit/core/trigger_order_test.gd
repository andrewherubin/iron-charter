extends "res://tests/framework/test_case.gd"
## Deterministic tests for player-chosen within-player trigger ordering (rule 5.6).

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _triggered(trigger: String, effects: Array) -> Dictionary:
	return {"kind": "triggered", "name": "Trig", "trigger": trigger, "effects": effects}


func _unit(card_id: String, faction: String, abilities: Array) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"abilities": abilities,
	}


func _filler(faction: String, count: int = 7) -> Array:
	var cards: Array = []
	for i in range(count):
		cards.append({"card_id": "f_%s_%d" % [faction, i], "name": "Filler", "kind": "unit", "factions": [faction]})
	return cards


func _twin_attack_config() -> Dictionary:
	var atk := _unit(
		"atk_twin",
		"industry",
		[
			_triggered("attack_declared", [{"op": "gain_life", "amount": 1}]),
			_triggered("attack_declared", [{"op": "gain_life", "amount": 2}]),
		]
	)
	var defender := _unit(
		"def_twin",
		"military",
		[
			_triggered("attacked", [{"op": "gain_life", "amount": 1}]),
			_triggered("attacked", [{"op": "gain_life", "amount": 2}]),
		]
	)
	return {
		"match_id": "trigger_order",
		"seed": 3,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": [atk] + _filler("industry")},
			{"name": "P2", "primary_faction": "military", "deck_config": [defender] + _filler("military")},
		],
	}


func _find_card(engine, seat: int, card_id: String) -> int:
	var player: Dictionary = engine.state.get_player(seat)
	for zone_name in ["hand", "deck"]:
		for raw_id in player["zones"].get(zone_name, []):
			var card: Dictionary = engine.state.card_instances[str(int(raw_id))]
			if str(card.get("card_id", "")) == card_id:
				return int(raw_id)
	return -1


func _place_ready_on_battlefield(engine, seat: int, hand_id: int) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	for zone_name in ["hand", "deck"]:
		var zone: Array = player["zones"].get(zone_name, [])
		var at := zone.find(hand_id)
		if at >= 0:
			zone.remove_at(at)
	player["zones"]["battlefield"].append(hand_id)
	var card: Dictionary = engine.state.card_instances[str(hand_id)]
	card["zone"] = "battlefield"
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false


func _engine_at_attack_pending_order() -> Dictionary:
	var engine = GameEngineScript.create_match(_twin_attack_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var atk_id := _find_card(engine, 0, "atk_twin")
	var def_id := _find_card(engine, 1, "def_twin")
	assert_true(atk_id != -1 and def_id != -1)
	_place_ready_on_battlefield(engine, 0, atk_id)
	_place_ready_on_battlefield(engine, 1, def_id)
	for _i in range(3):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	var attack: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": atk_id, "target_seat": 1}]},
			}
		)
	)
	assert_true(attack.get("ok", false), "attack should declare: %s" % str(attack))
	return {"engine": engine, "atk_id": atk_id, "def_id": def_id, "attack": attack}


func test_trigger_order_prompt_isolates_seat_and_preserves_apnap() -> void:
	var setup := _engine_at_attack_pending_order()
	var engine = setup["engine"]
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("type", "")), "trigger_order")
	assert_eq(int(pending.get("seat", -1)), 0, "active seat chooses first")
	var triggers: Array = pending.get("triggers", [])
	assert_eq(triggers.size(), 2, "only the active seat's triggers are offered first")
	assert_eq(engine.state.pending_triggers.size(), 4, "both seats' triggers are queued (APNAP)")
	for raw_trigger in triggers:
		assert_eq(str((raw_trigger as Dictionary).get("source_kind", "")), "ability")
		assert_eq(str((raw_trigger as Dictionary).get("trigger", "")), "attack_declared")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	assert_eq(legal.size(), 2, "one order action per candidate trigger")
	for raw_action in legal:
		var action: Dictionary = raw_action
		assert_eq(int(action.get("actor", -1)), 0)
		assert_eq(str(action.get("type", "")), "order_triggers")
	var choose_second := -1
	for raw_trigger2 in triggers:
		var entry: Dictionary = raw_trigger2
		if int(entry.get("ability_index", -1)) == 1:
			choose_second = int(entry.get("index", -1))
	assert_true(choose_second > 0)
	var choose_first_res: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "order_triggers",
				"payload": {"trigger_index": choose_second},
			}
		)
	)
	assert_true(choose_first_res.get("ok", false), "order should resolve: %s" % str(choose_first_res))
	assert_eq(int(engine.state.get_player(0)["life"]), 33, "P1's two triggers resolved (2 then 1)")
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "P2 triggers have not resolved yet")
	var resolved_indices: Array = []
	for ev in choose_first_res.get("events", []):
		if str((ev as Dictionary).get("type", "")) == "ability_trigger_resolved":
			resolved_indices.append(int((ev as Dictionary).get("payload", {}).get("ability_index", -1)))
	assert_eq(resolved_indices, [1, 0], "chosen ability resolves first, then remaining P1 trigger")
	# P2 (non-active) triggers are now next in APNAP order and require their own choice.
	pending = engine.state.pending_decision
	assert_eq(str(pending.get("type", "")), "trigger_order")
	assert_eq(int(pending.get("seat", -1)), 1)
	var p2_triggers: Array = pending.get("triggers", [])
	assert_eq(p2_triggers.size(), 2)
	var p2_legal: Array = LegalActionsScript.list_legal_actions(engine)
	assert_eq(p2_legal.size(), 2)
	var p2_choice := int((p2_triggers[1] as Dictionary).get("index", -1))
	var choose_p2: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "order_triggers",
				"payload": {"trigger_index": p2_choice},
			}
		)
	)
	assert_true(choose_p2.get("ok", false), "P2 order should resolve: %s" % str(choose_p2))
	assert_eq(int(engine.state.get_player(1)["life"]), 33)
	assert_true((engine.state.pending_triggers as Array).is_empty())
	assert_eq(
		str(engine.state.pending_decision.get("type", "")),
		"combat",
		"deferred combat blocks window opens after all triggers resolve"
	)


func test_trigger_order_validation_rejects_bad_actions_without_mutation() -> void:
	# Calling order_triggers with no pending trigger-order decision is stable-error rejected.
	var fresh = GameEngineScript.create_match(_twin_attack_config())
	assert_true(
		fresh.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var fresh_hash: String = fresh.state.state_hash()
	var no_pending: Dictionary = (
		fresh
		. submit_action(
			{
				"action_id": int(fresh.state.next_action_id),
				"actor": 0,
				"type": "order_triggers",
				"payload": {"trigger_index": 0},
			}
		)
	)
	assert_false(no_pending.get("ok", true))
	assert_eq(str(no_pending.get("error", "")), "NO_PENDING_TRIGGER_ORDER")
	assert_eq(fresh.state.state_hash(), fresh_hash)
	var setup := _engine_at_attack_pending_order()
	var engine = setup["engine"]
	var hash_before: String = engine.state.state_hash()
	var wrong_actor: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 1,
				"type": "order_triggers",
				"payload": {"trigger_index": 0},
			}
		)
	)
	assert_eq(str(wrong_actor.get("error", "")), "NOT_DECISION_CONTROLLER")
	assert_eq(engine.state.state_hash(), hash_before)
	var bad_payloads: Array = [
		"not-a-dict",
		{},
		{"trigger_index": "0"},
		{"trigger_index": true},
		{"trigger_index": 0.5},
		{"trigger_index": -1},
		{"trigger_index": 99},
		{"trigger_index": 2},
	]
	for payload in bad_payloads:
		var res: Dictionary = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "order_triggers",
					"payload": payload,
				}
			)
		)
		assert_false(res.get("ok", true), "bad order should reject: %s" % str(payload))
		assert_eq(str(res.get("error", "")), "INVALID_TRIGGER_ORDER")
		assert_eq(engine.state.state_hash(), hash_before)
	var end_phase: Dictionary = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
	)
	assert_false(end_phase.get("ok", true))
	assert_eq(str(end_phase.get("error", "")), "PENDING_DECISION")
	assert_eq(engine.state.state_hash(), hash_before)
	# Integral floats (JSON numbers) are accepted for the valid second candidate.
	var valid_float: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "order_triggers",
				"payload": {"trigger_index": 1.0},
			}
		)
	)
	assert_true(valid_float.get("ok", false), "integral float index should work: %s" % str(valid_float))


func test_trigger_order_pending_is_redacted_from_opponent_view() -> void:
	var setup := _engine_at_attack_pending_order()
	var engine = setup["engine"]
	var own_view: Dictionary = engine.get_player_view(0)
	var own_pending: Dictionary = own_view.get("pending_decision", {})
	assert_eq(str(own_pending.get("type", "")), "trigger_order")
	assert_eq((own_pending.get("triggers", []) as Array).size(), 2)
	var opponent_view: Dictionary = engine.get_player_view(1)
	var opp_pending: Dictionary = opponent_view.get("pending_decision", {})
	assert_eq(str(opp_pending.get("type", "")), "trigger_order")
	assert_eq(int(opp_pending.get("seat", -1)), 0)
	assert_eq(int(opp_pending.get("count", -1)), 2)
	assert_false(opp_pending.has("triggers"), "opponent must not see trigger source details")
	var opp_text := JSON.stringify(opp_pending)
	assert_false(opp_text.contains("source_instance_id"))
	assert_false(opp_text.contains("ability_index"))
	assert_false(opp_text.contains("atk_twin"))
