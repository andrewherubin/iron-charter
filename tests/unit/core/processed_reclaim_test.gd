extends "res://tests/framework/test_case.gd"
## Deterministic regression coverage for the processed-pile reclaim/movement mechanic:
## processing capacity loss, destination moves, state cleanup, targeting/each,
## tokens, events, triggers, telemetry, scenario probe targets, and bot scoring.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const EffectExecutorScript = preload("res://src/core/effect_executor.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func _unit(card_id: String, factions: Array, power: int = 1, toughness: int = 1) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": factions,
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


func _directive_config(card_id: String, factions: Array, effects: Array) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "directive",
		"factions": factions,
		"cost": {"generic": 0, "pips": {}},
		"effects": effects,
	}


func _filler_units(faction: String, count: int = 12) -> Array:
	var deck: Array = []
	for i in range(count):
		deck.append(_unit("filler_%s_%d" % [faction, i], [faction]))
	return deck


func _new_engine(
	p1_faction: String = "industry", p2_faction: String = "military", token_defs: Dictionary = {}
) -> GameEngine:
	return (
		GameEngineScript
		. create_match(
			{
				"match_id": "processed_reclaim",
				"seed": 4321,
				"first_player_seat": 0,
				"players":
				[
					{"name": "P1", "primary_faction": p1_faction, "deck_config": _filler_units(p1_faction)},
					{"name": "P2", "primary_faction": p2_faction, "deck_config": _filler_units(p2_faction)},
				],
				"token_defs": token_defs,
			}
		)
	)


func _act(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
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


func _ok(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	var result := _act(engine, actor, action_type, payload)
	assert_true(result.get("ok", false), "%s should succeed: %s" % [action_type, str(result)])
	return result


func _to_development(engine) -> void:
	_ok(engine, 0, "start_match", {})
	_ok(engine, 0, "end_phase", {})
	_ok(engine, 0, "end_phase", {})
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)


func _process_card(engine, seat: int, instance_id: int, faction: String) -> Dictionary:
	return _ok(
		engine,
		seat,
		"process_card",
		{"instance_id": instance_id, "resource_faction": faction},
	)


func _inject_directive(engine, seat: int, card_id: String, factions: Array, effects: Array) -> int:
	var config := _directive_config(card_id, factions, effects)
	var instance_id: int = engine._create_card_instance(seat, config, "hand")
	engine.state.get_player(seat)["zones"]["hand"].append(instance_id)
	return instance_id


func _find_in_hand(engine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


func _play_directive(engine, seat: int, card_id: String, targets: Array = []) -> Dictionary:
	var instance_id := _find_in_hand(engine, seat, card_id)
	assert_true(instance_id >= 0, "%s should be in hand" % card_id)
	var payload := {"instance_id": instance_id, "payment": {}}
	if not targets.is_empty():
		payload["targets"] = targets
	return _ok(engine, seat, "play_directive", payload)


func _seed_processed(engine, seat: int, card_id: String, factions: Array, chosen_faction: String) -> int:
	var config := _unit(card_id, factions)
	var instance_id: int = engine._create_card_instance(seat, config, "processing_zone")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["processing_zone"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "processing_zone"
	card["face_up"] = true
	card["processed_faction"] = chosen_faction
	var resources: Dictionary = player.get("resources", {})
	if resources.has(chosen_faction):
		resources[chosen_faction]["capacity"] = int(resources[chosen_faction].get("capacity", 0)) + 1
		resources[chosen_faction]["available"] = int(resources[chosen_faction].get("available", 0)) + 1
	return instance_id


func _spawn_battlefield_unit(engine, seat: int, card_id: String, faction: String, trigger_effects: Array = []) -> int:
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 3,
		"abilities": [],
	}
	if not trigger_effects.is_empty():
		config["abilities"] = [
			{
				"kind": "triggered",
				"name": "Watcher",
				"trigger": "processing_left",
				"condition": "",
				"cost": {},
				"effects": trigger_effects,
				"once_per_turn": false,
				"timing": "",
			}
		]
	var instance_id: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["battlefield"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return instance_id


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _event_index(events: Array, event_type: String) -> int:
	for i in range(events.size()):
		var event: Dictionary = events[i]
		if str(event.get("type", "")) == event_type:
			return i
	return -1


func _assert_card_state(card: Dictionary, destination: String) -> void:
	assert_eq(str(card.get("zone", "")), "deck" if destination == "deck_top" else destination)
	assert_eq(str(card.get("processed_faction", "stale")), "", "processed_faction must be cleared")
	assert_eq(int(card.get("damage", -1)), 0, "damage must be cleared")
	assert_false(bool(card.get("committed", true)), "committed must be cleared")
	assert_false(card.has("pinned"), "pinned must be cleared")
	if destination == "hand":
		assert_false(bool(card.get("face_up", true)), "hand card is face down")
		assert_false(bool(card.get("ready", true)))
		assert_false(bool(card.get("summoning_sick", true)))
	elif destination == "graveyard":
		assert_true(bool(card.get("face_up", false)), "graveyard card is face up")
		assert_false(bool(card.get("ready", true)))
		assert_false(bool(card.get("summoning_sick", true)))
	elif destination == "battlefield":
		assert_true(bool(card.get("face_up", false)), "battlefield card is face up")
		assert_true(bool(card.get("ready", false)), "battlefield card is ready")
		assert_true(bool(card.get("summoning_sick", false)), "battlefield card enters summoning sick")
	elif destination == "deck_top":
		assert_false(bool(card.get("face_up", true)), "deck card is face down")
		assert_false(bool(card.get("ready", true)))
		assert_false(bool(card.get("summoning_sick", true)))


func test_reclaim_to_hand_removes_capacity_and_clears_processed_state() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var unit_id := int(p1["zones"]["hand"][0])
	_process_card(engine, 0, unit_id, "industry")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	assert_eq(int(p1["resources"]["industry"]["available"]), 2)
	assert_eq(str(engine.state.card_instances[str(unit_id)].get("processed_faction", "")), "industry")
	var card: Dictionary = engine.state.card_instances[str(unit_id)]
	card["damage"] = 2
	card["pinned"] = true
	_inject_directive(
		engine,
		0,
		"dir_reclaim",
		["industry"],
		[{"op": "reclaim_processed", "count": 1, "destination": "hand"}],
	)
	var result := _play_directive(engine, 0, "dir_reclaim")
	var events: Array = result.get("events", [])
	var lost_events := _events_of_type(events, "resource_capacity_lost")
	assert_eq(lost_events.size(), 1, "leaving processing emits one capacity loss event")
	var lost_payload: Dictionary = (lost_events[0] as Dictionary).get("payload", {})
	assert_eq(str(lost_payload.get("faction", "")), "industry")
	assert_eq(int(lost_payload.get("amount", 0)), 1)
	assert_eq(int(lost_payload.get("capacity_before", 0)), 2)
	assert_eq(int(lost_payload.get("capacity_after", 0)), 1)
	assert_eq(int(lost_payload.get("available_before", 0)), 2)
	assert_eq(int(lost_payload.get("available_after", 0)), 1)
	assert_eq(int(lost_payload.get("instance_id", -1)), unit_id)
	var reclaimed_events := _events_of_type(events, "card_reclaimed")
	assert_eq(reclaimed_events.size(), 1, "reclaim emits one card_reclaimed event")
	var reclaimed: Dictionary = reclaimed_events[0]
	assert_eq(int(reclaimed.get("actor", -1)), 0)
	var reclaimed_payload: Dictionary = reclaimed.get("payload", {})
	assert_eq(int(reclaimed_payload.get("instance_id", -1)), unit_id)
	assert_eq(int(reclaimed_payload.get("owner_seat", -1)), 0)
	assert_eq(str(reclaimed_payload.get("destination", "")), "hand")
	assert_eq(str(reclaimed_payload.get("resource_faction", "")), "industry")
	assert_true(
		_event_index(events, "resource_capacity_lost") < _event_index(events, "card_reclaimed"),
		"capacity is removed as the card leaves the processing zone, before reclaim event",
	)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_eq(int(p1["resources"]["military"]["capacity"]), 0)
	assert_eq(int(p1["resources"]["military"]["available"]), 0)
	assert_false(p1["zones"]["processing_zone"].has(unit_id))
	assert_true(p1["zones"]["hand"].has(unit_id))
	var moved: Dictionary = engine.state.card_instances[str(unit_id)]
	_assert_card_state(moved, "hand")
	var view_own: Dictionary = engine.get_player_view(0)
	assert_eq(int(view_own["you"]["zones"]["processing_zone"]["count"]), 0)
	var view_opp: Dictionary = engine.get_player_view(1)
	assert_eq(int(view_opp["players"][0]["zones"]["processing_zone"]["count"]), 0)
	assert_false(view_opp["players"][0]["zones"]["hand"].has("cards"), "opponent hand stays hidden")


func test_capacity_loss_clamps_available_and_never_goes_negative() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["military"] = {"capacity": 5, "available": 3}
	var unit_id := int(p1["zones"]["hand"][0])
	_process_card(engine, 0, unit_id, "industry")
	p1["resources"]["industry"]["available"] = 0
	_inject_directive(engine, 0, "dir_reclaim", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	var result := _play_directive(engine, 0, "dir_reclaim")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 0, "available never goes negative")
	assert_eq(int(p1["resources"]["military"]["capacity"]), 5, "other faction capacity untouched")
	assert_eq(int(p1["resources"]["military"]["available"]), 3, "other faction available untouched")
	var lost_payload: Dictionary = (
		(_events_of_type(result.get("events", []), "resource_capacity_lost")[0] as Dictionary).get("payload", {})
	)
	assert_eq(int(lost_payload.get("available_after", -1)), 0)

	# Partial spend: the granted point is removed from available first, clamped at zero.
	var engine2 := _new_engine()
	_to_development(engine2)
	var p1b: Dictionary = engine2.state.get_player(0)
	var unit_b := int(p1b["zones"]["hand"][0])
	_process_card(engine2, 0, unit_b, "industry")
	p1b["resources"]["industry"]["available"] = 1
	_inject_directive(engine2, 0, "dir_reclaim", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	_play_directive(engine2, 0, "dir_reclaim")
	assert_eq(int(p1b["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1b["resources"]["industry"]["available"]), 0, "available clamps to new capacity/non-negative")

	# Corrupt/zero capacity floor: removing a processed card never drives capacity below zero.
	var engine3 := _new_engine()
	_to_development(engine3)
	var p1c: Dictionary = engine3.state.get_player(0)
	var unit_c := int(p1c["zones"]["hand"][0])
	_process_card(engine3, 0, unit_c, "industry")
	p1c["resources"]["industry"]["capacity"] = 0
	p1c["resources"]["industry"]["available"] = 0
	_inject_directive(engine3, 0, "dir_reclaim", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	var result3 := _play_directive(engine3, 0, "dir_reclaim")
	assert_eq(int(p1c["resources"]["industry"]["capacity"]), 0, "capacity never below zero")
	assert_eq(int(p1c["resources"]["industry"]["available"]), 0, "available never below zero")
	var lost3: Dictionary = (_events_of_type(result3.get("events", []), "resource_capacity_lost")[0] as Dictionary).get(
		"payload", {}
	)
	assert_eq(int(lost3.get("amount", -1)), 0, "clamped loss reports zero actual capacity removed")


func test_core_remove_from_processing_zone_removes_capacity_without_effect() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var unit_id := int(p1["zones"]["hand"][0])
	_process_card(engine, 0, unit_id, "industry")
	var events: Array = []
	assert_true(engine._remove_from_zone(p1, "processing_zone", unit_id, events))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_eq(str(engine.state.card_instances[str(unit_id)].get("processed_faction", "stale")), "")
	var lost := _events_of_type(events, "resource_capacity_lost")
	assert_eq(lost.size(), 1)
	assert_eq(int((lost[0] as Dictionary).get("payload", {}).get("amount", 0)), 1)


func test_dual_faction_processed_card_removes_chosen_faction_capacity_only() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var dual_id: int = engine._create_card_instance(0, _unit("dual_unit", ["industry", "military"]), "hand")
	p1["zones"]["hand"].append(dual_id)
	_process_card(engine, 0, dual_id, "military")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["military"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["military"]["available"]), 1)
	_inject_directive(engine, 0, "dir_reclaim", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	var result := _play_directive(engine, 0, "dir_reclaim")
	assert_eq(int(p1["resources"]["military"]["capacity"]), 0, "chosen faction loses its capacity")
	assert_eq(int(p1["resources"]["military"]["available"]), 0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "primary faction capacity unchanged")
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	var lost := _events_of_type(result.get("events", []), "resource_capacity_lost")
	assert_eq(lost.size(), 1)
	assert_eq(str((lost[0] as Dictionary).get("payload", {}).get("faction", "")), "military")


func test_reclaim_destinations_clear_processed_state() -> void:
	for raw_destination in ["graveyard", "battlefield", "deck_top"]:
		var destination := str(raw_destination)
		var engine := _new_engine()
		_to_development(engine)
		var p1: Dictionary = engine.state.get_player(0)
		var unit_id := int(p1["zones"]["hand"][0])
		_process_card(engine, 0, unit_id, "industry")
		var card: Dictionary = engine.state.card_instances[str(unit_id)]
		card["damage"] = 2
		card["pinned"] = true
		card["committed"] = true
		card["ready"] = true
		_inject_directive(
			engine,
			0,
			"dir_reclaim",
			["industry"],
			[{"op": "reclaim_processed", "count": 1, "destination": destination}],
		)
		var deck_before: Array = (p1["zones"]["deck"] as Array).duplicate()
		var result := _play_directive(engine, 0, "dir_reclaim")
		assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, destination)
		assert_false(p1["zones"]["processing_zone"].has(unit_id), destination)
		_assert_card_state(engine.state.card_instances[str(unit_id)], destination)
		if destination == "graveyard":
			assert_true(p1["zones"]["graveyard"].has(unit_id))
		elif destination == "battlefield":
			assert_true(p1["zones"]["battlefield"].has(unit_id))
		elif destination == "deck_top":
			assert_eq((p1["zones"]["deck"] as Array).size(), deck_before.size() + 1)
			assert_eq(int(p1["zones"]["deck"][0]), unit_id, "deck_top puts the card on top")
		var reclaimed := _events_of_type(result.get("events", []), "card_reclaimed")
		assert_eq(reclaimed.size(), 1)
		var payload: Dictionary = (reclaimed[0] as Dictionary).get("payload", {})
		assert_eq(str(payload.get("destination", "")), destination)


func test_reclaim_defaults_to_hand_and_zero_count_is_noop() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var unit_id := int(p1["zones"]["hand"][0])
	_process_card(engine, 0, unit_id, "industry")
	_inject_directive(engine, 0, "dir_nop", ["industry"], [{"op": "reclaim_processed", "count": 0}])
	var noop := _play_directive(engine, 0, "dir_nop")
	assert_true(p1["zones"]["processing_zone"].has(unit_id), "count 0 moves nothing")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	assert_true(_events_of_type(noop.get("events", []), "card_reclaimed").is_empty())
	_inject_directive(engine, 0, "dir_default", ["industry"], [{"op": "reclaim_processed"}])
	_play_directive(engine, 0, "dir_default")
	assert_true(p1["zones"]["hand"].has(unit_id), "omitted destination defaults to hand")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)


func test_reclaim_count_uses_topmost_order_and_faction_filter() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var a := _seed_processed(engine, 0, "proc_a", ["industry"], "industry")
	var b := _seed_processed(engine, 0, "proc_b", ["industry", "military"], "military")
	var c := _seed_processed(engine, 0, "proc_c", ["industry"], "industry")
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 3)
	assert_eq(int(p1["resources"]["military"]["capacity"]), 1)
	_inject_directive(
		engine,
		0,
		"dir_two",
		["industry"],
		[{"op": "reclaim_processed", "count": 2, "destination": "hand"}],
	)
	var result := _play_directive(engine, 0, "dir_two")
	assert_true(p1["zones"]["hand"].has(c), "topmost processed card moved first")
	assert_true(p1["zones"]["hand"].has(b), "next topmost processed card moved second")
	assert_false(p1["zones"]["hand"].has(a), "older processed card remains")
	assert_eq(p1["zones"]["processing_zone"], [a])
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	assert_eq(int(p1["resources"]["military"]["capacity"]), 0)
	var reclaimed := _events_of_type(result.get("events", []), "card_reclaimed")
	assert_eq(reclaimed.size(), 2)
	assert_eq(int((reclaimed[0] as Dictionary).get("payload", {}).get("instance_id", -1)), c)
	assert_eq(int((reclaimed[1] as Dictionary).get("payload", {}).get("instance_id", -1)), b)

	var engine2 := _new_engine()
	_to_development(engine2)
	var a2 := _seed_processed(engine2, 0, "proc_a", ["industry"], "industry")
	var b2 := _seed_processed(engine2, 0, "proc_b", ["industry", "military"], "military")
	var c2 := _seed_processed(engine2, 0, "proc_c", ["industry"], "industry")
	var p1b: Dictionary = engine2.state.get_player(0)
	_inject_directive(
		engine2,
		0,
		"dir_filter",
		["industry"],
		[{"op": "reclaim_processed", "count": 2, "destination": "hand", "faction": "industry"}],
	)
	_play_directive(engine2, 0, "dir_filter")
	assert_true(p1b["zones"]["hand"].has(c2))
	assert_true(p1b["zones"]["hand"].has(a2))
	assert_false(p1b["zones"]["hand"].has(b2), "non-matching processed faction is skipped")
	assert_eq(p1b["zones"]["processing_zone"], [b2])
	assert_eq(int(p1b["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1b["resources"]["military"]["capacity"]), 1)


func test_move_from_processing_scopes_validate_targets_and_route_to_owner() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var own_id := _seed_processed(engine, 0, "own_proc", ["industry"], "industry")
	var opp_id := _seed_processed(engine, 1, "opp_proc", ["military"], "military")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 2)
	var dir_id := _inject_directive(
		engine,
		0,
		"dir_move",
		["industry"],
		[{"op": "move_from_processing", "destination": "graveyard", "target": {"scope": "opposing_processed"}}],
	)
	assert_eq(EffectExecutorScript.get_legal_card_targets(engine, 0, "opposing_processed"), [opp_id])
	assert_eq(EffectExecutorScript.get_legal_card_targets(engine, 0, "own_processed"), [own_id])
	assert_eq(EffectExecutorScript.get_legal_card_targets(engine, 0, "any_processed"), [own_id, opp_id])
	var hash_before := engine.state.state_hash()
	var invalid := _act(
		engine,
		0,
		"play_directive",
		{"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": own_id}]},
	)
	assert_false(invalid.get("ok", true), "own processed card is not an opposing_processed target")
	assert_eq(str(invalid.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before, "rejected target must not mutate state")
	var result := _play_directive(engine, 0, "dir_move", [{"instance_id": opp_id}])
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1, "target owner loses capacity")
	assert_eq(int(p2["resources"]["military"]["available"]), 1)
	assert_false(p2["zones"]["processing_zone"].has(opp_id))
	assert_true(p2["zones"]["graveyard"].has(opp_id), "moved to owner graveyard")
	assert_false(p1["zones"]["graveyard"].has(opp_id))
	assert_true(p1["zones"]["processing_zone"].has(own_id), "untargeted own processed card stays")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	_assert_card_state(engine.state.card_instances[str(opp_id)], "graveyard")
	var lost := _events_of_type(result.get("events", []), "resource_capacity_lost")
	assert_eq(lost.size(), 1)
	assert_eq(int((lost[0] as Dictionary).get("actor", -1)), 1)
	var reclaimed := _events_of_type(result.get("events", []), "card_reclaimed")
	assert_eq(reclaimed.size(), 1)
	assert_eq(int((reclaimed[0] as Dictionary).get("actor", -1)), 0)
	var payload: Dictionary = (reclaimed[0] as Dictionary).get("payload", {})
	assert_eq(int(payload.get("owner_seat", -1)), 1)
	assert_eq(str(payload.get("destination", "")), "graveyard")
	# Own processed card can be targeted by own_processed and sent to battlefield.
	_inject_directive(
		engine,
		0,
		"dir_own",
		["industry"],
		[{"op": "move_from_processing", "destination": "battlefield", "target": {"scope": "own_processed"}}],
	)
	_play_directive(engine, 0, "dir_own", [{"instance_id": own_id}])
	assert_true(p1["zones"]["battlefield"].has(own_id))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	_assert_card_state(engine.state.card_instances[str(own_id)], "battlefield")
	# Non-processing cards are invalid targets even under any_processed.
	var battlefield_only := _spawn_battlefield_unit(engine, 0, "bf_unit", "industry")
	var non_processing: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine,
		0,
		[{"op": "move_from_processing", "target": {"scope": "any_processed"}}],
		[{"instance_id": battlefield_only}],
		{}
	)
	assert_false(non_processing.get("ok", true))
	assert_eq(str(non_processing.get("error", "")), "INVALID_TARGET")


func test_move_from_processing_opponent_card_to_hand_enters_owner_hand() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var opp_id := _seed_processed(engine, 1, "opp_proc", ["military"], "military")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var p1_hand_before: int = p1["zones"]["hand"].size()
	var p2_hand_before: int = p2["zones"]["hand"].size()
	_inject_directive(
		engine,
		0,
		"dir_move_hand",
		["industry"],
		[{"op": "move_from_processing", "destination": "hand", "target": {"scope": "opposing_processed"}}],
	)
	_play_directive(engine, 0, "dir_move_hand", [{"instance_id": opp_id}])
	assert_eq(p2["zones"]["hand"].size(), p2_hand_before + 1, "card enters its owner's hand")
	assert_true(p2["zones"]["hand"].has(opp_id))
	assert_false(p1["zones"]["hand"].has(opp_id))
	assert_eq(p1["zones"]["hand"].size(), p1_hand_before, "directive left and no card entered actor hand")
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1)
	_assert_card_state(engine.state.card_instances[str(opp_id)], "hand")


func test_move_from_processing_each_moves_all_and_requires_targets() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var own_id := _seed_processed(engine, 0, "own_proc", ["industry"], "industry")
	var opp_id := _seed_processed(engine, 1, "opp_proc", ["military"], "military")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	_inject_directive(
		engine,
		0,
		"dir_each",
		["industry"],
		[
			{
				"op": "move_from_processing",
				"destination": "graveyard",
				"target": {"scope": "any_processed"},
				"each": true,
			}
		],
	)
	var result := _play_directive(engine, 0, "dir_each")
	assert_true(p1["zones"]["graveyard"].has(own_id))
	assert_true(p2["zones"]["graveyard"].has(opp_id))
	assert_true(p1["zones"]["processing_zone"].is_empty())
	assert_true(p2["zones"]["processing_zone"].is_empty())
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1)
	assert_eq(_events_of_type(result.get("events", []), "resource_capacity_lost").size(), 2)
	assert_eq(_events_of_type(result.get("events", []), "card_reclaimed").size(), 2)

	var engine2 := _new_engine()
	_to_development(engine2)
	var dir_id := _inject_directive(
		engine2,
		0,
		"dir_each_none",
		["industry"],
		[
			{
				"op": "move_from_processing",
				"destination": "graveyard",
				"target": {"scope": "any_processed"},
				"each": true,
			}
		],
	)
	var legal := LegalActionsScript.list_legal_actions(engine2)
	for raw in legal:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "play_directive":
			var payload: Dictionary = (raw as Dictionary).get("payload", {})
			assert_ne(int(payload.get("instance_id", -1)), dir_id, "no legal play without processed targets")
	var rejected := _act(engine2, 0, "play_directive", {"instance_id": dir_id, "payment": {}})
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "INVALID_TARGET")


func test_effect_validation_rejects_invalid_destination_and_target() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var own_id := _seed_processed(engine, 0, "own_proc", ["industry"], "industry")
	var opp_id := _seed_processed(engine, 1, "opp_proc", ["military"], "military")
	var bad_dest: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "reclaim_processed", "destination": "exile"}], [], {}
	)
	assert_false(bad_dest.get("ok", true))
	assert_eq(str(bad_dest.get("error", "")), "INVALID_EFFECT")
	var bad_target_dest: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine,
		0,
		[{"op": "move_from_processing", "destination": "exile", "target": {"scope": "own_processed"}}],
		[{"instance_id": own_id}],
		{}
	)
	assert_false(bad_target_dest.get("ok", true))
	assert_eq(str(bad_target_dest.get("error", "")), "INVALID_EFFECT")
	# Default scope for move_from_processing is own_processed.
	var default_scope_ok: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "move_from_processing", "destination": "hand"}], [{"instance_id": own_id}], {}
	)
	assert_true(default_scope_ok.get("ok", false))
	var default_scope_bad: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "move_from_processing", "destination": "hand"}], [{"instance_id": opp_id}], {}
	)
	assert_false(default_scope_bad.get("ok", true))
	assert_eq(str(default_scope_bad.get("error", "")), "INVALID_TARGET")
	var missing_target: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "move_from_processing", "target": {"scope": "any_processed"}}], [{"instance_id": 999999}], {}
	)
	assert_false(missing_target.get("ok", true))
	assert_eq(str(missing_target.get("error", "")), "INVALID_TARGET")


func test_processing_tokens_are_removed_and_missing_instances_skipped() -> void:
	var token_defs := ContentRuntimeScript.token_defs_to_runtime(
		[
			{
				"id": "test_token",
				"name": "Test Token",
				"factions": ["industry"],
				"power": 1,
				"toughness": 1,
				"abilities": []
			}
		]
	)
	var engine := _new_engine("industry", "military", token_defs)
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var token_id := engine.create_token_instance(0, "test_token")
	assert_true(token_id > 0)
	var cleanup_events: Array = []
	engine._remove_from_zone(p1, "battlefield", token_id, cleanup_events)
	p1["zones"]["processing_zone"].append(token_id)
	var token_card: Dictionary = engine.state.card_instances[str(token_id)]
	token_card["zone"] = "processing_zone"
	token_card["face_up"] = true
	token_card["processed_faction"] = "industry"
	p1["resources"]["industry"]["capacity"] = int(p1["resources"]["industry"]["capacity"]) + 1
	p1["resources"]["industry"]["available"] = int(p1["resources"]["industry"]["available"]) + 1
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	_inject_directive(engine, 0, "dir_reclaim", ["industry"], [{"op": "reclaim_processed", "destination": "graveyard"}])
	var result := _play_directive(engine, 0, "dir_reclaim")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "token leaving processing loses capacity")
	assert_false(p1["zones"]["graveyard"].has(token_id))
	assert_false(p1["zones"]["processing_zone"].has(token_id))
	assert_false(engine.state.card_instances.has(str(token_id)), "token instance is erased")
	var removed := _events_of_type(result.get("events", []), "token_removed")
	assert_eq(removed.size(), 1)
	assert_eq(int((removed[0] as Dictionary).get("payload", {}).get("target_instance_id", -1)), token_id)
	assert_true(_events_of_type(result.get("events", []), "card_reclaimed").is_empty())

	# Orphaned ids in the processing zone are skipped deterministically.
	p1["zones"]["processing_zone"].append(999999)
	_inject_directive(engine, 0, "dir_again", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	var second := _play_directive(engine, 0, "dir_again")
	assert_true(_events_of_type(second.get("events", []), "card_reclaimed").is_empty())
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	var bad_target: Dictionary = EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "move_from_processing", "target": {"scope": "any_processed"}}], [{"instance_id": 999999}], {}
	)
	assert_false(bad_target.get("ok", true))


func test_processing_left_trigger_fires_for_owner_and_composes_with_followup() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var unit_id := int(p1["zones"]["hand"][0])
	_process_card(engine, 0, unit_id, "industry")
	var p1_hand_after_process: int = p1["zones"]["hand"].size()
	var watcher_p1 := _spawn_battlefield_unit(engine, 0, "watcher_p1", "industry", [{"op": "draw_cards", "count": 1}])
	var watcher_p2 := _spawn_battlefield_unit(engine, 1, "watcher_p2", "military", [{"op": "draw_cards", "count": 1}])
	var p2_hand_before: int = p2["zones"]["hand"].size()
	var dir_id := _inject_directive(
		engine,
		0,
		"dir_combo",
		["industry"],
		[
			{"op": "reclaim_processed", "count": 1, "destination": "hand"},
			{"op": "draw_cards", "count": 1},
			{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}},
		],
	)
	assert_false(watcher_p1 <= 0)
	assert_false(watcher_p2 <= 0)
	var legal := LegalActionsScript.list_legal_actions(engine)
	var play_actions: Array = []
	for raw in legal:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "play_directive":
			var payload: Dictionary = (raw as Dictionary).get("payload", {})
			if int(payload.get("instance_id", -1)) == dir_id:
				play_actions.append(raw)
	assert_eq(play_actions.size(), 1, "composed reclaim+draw+damage directive has one legal target option")
	var chosen: Dictionary = (play_actions[0] as Dictionary).duplicate(true)
	var payload0: Dictionary = chosen.get("payload", {})
	var target_list: Array = payload0.get("targets", [])
	assert_eq(target_list.size(), 3, "one target slot per effect")
	assert_true((target_list[0] as Dictionary).is_empty(), "non-targeted reclaim has an empty slot")
	assert_true((target_list[1] as Dictionary).is_empty(), "non-targeted draw has an empty slot")
	assert_eq(target_list[2], {"seat": 1}, "only opponent player target for any_opponent")
	chosen["action_id"] = int(engine.state.next_action_id)
	var result := engine.submit_action(chosen)
	assert_true(result.get("ok", false), "composed directive should resolve: %s" % str(result))
	assert_true(p1["zones"]["hand"].has(unit_id), "reclaimed card in hand")
	assert_false(p1["zones"]["processing_zone"].has(unit_id))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_eq(int(p2["life"]), 28, "follow-up deal_damage_to_player resolves")
	assert_eq(
		p1["zones"]["hand"].size(),
		p1_hand_after_process + 3,
		"directive played (-1), reclaimed (+1), draw (+1), processing_left trigger draw (+1)",
	)
	assert_eq(p2["zones"]["hand"].size(), p2_hand_before, "opponent processing_left trigger does not fire")
	var trigger_events := _events_of_type(result.get("events", []), "ability_trigger_resolved")
	var p1_trigger := false
	var p2_trigger := false
	for raw_ev in trigger_events:
		var ev_payload: Dictionary = (raw_ev as Dictionary).get("payload", {})
		if str(ev_payload.get("trigger", "")) != "processing_left":
			continue
		if int(ev_payload.get("source_instance_id", -1)) == watcher_p1:
			p1_trigger = true
		if int(ev_payload.get("source_instance_id", -1)) == watcher_p2:
			p2_trigger = true
	assert_true(p1_trigger, "owner's processing_left trigger resolves")
	assert_false(p2_trigger, "opponent's processing_left trigger does not resolve for another player's pile")


func test_reprocess_after_reclaim_and_elimination_cleanup() -> void:
	var engine := _new_engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var unit_id := int(p1["zones"]["hand"][0])
	_process_card(engine, 0, unit_id, "industry")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	_inject_directive(engine, 0, "dir_reclaim1", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	_play_directive(engine, 0, "dir_reclaim1")
	assert_true(p1["zones"]["hand"].has(unit_id))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(str(engine.state.card_instances[str(unit_id)].get("processed_faction", "stale")), "")
	_inject_directive(engine, 0, "dir_extra", ["industry"], [{"op": "extra_processing"}])
	_play_directive(engine, 0, "dir_extra")
	assert_false(bool(p1["turn"]["has_processed"]), "extra_processing allows reprocessing")
	_process_card(engine, 0, unit_id, "industry")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2, "reprocessing grants capacity again")
	assert_true(p1["zones"]["processing_zone"].has(unit_id))
	_inject_directive(engine, 0, "dir_reclaim2", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	_play_directive(engine, 0, "dir_reclaim2")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "capacity removed again exactly once")
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_true(p1["zones"]["hand"].has(unit_id))
	assert_true(p1["zones"]["processing_zone"].is_empty())

	# Elimination clears processing zone and zeroes resources without negative values.
	var engine2 := _new_engine()
	_to_development(engine2)
	var p1b: Dictionary = engine2.state.get_player(0)
	var unit_b := int(p1b["zones"]["hand"][0])
	_process_card(engine2, 0, unit_b, "industry")
	assert_eq(int(p1b["resources"]["industry"]["capacity"]), 2)
	var concede := _ok(engine2, 0, "concede", {})
	assert_eq(int(p1b["status"]), GameStateScript.PlayerStatus.ELIMINATED)
	assert_true(p1b["zones"]["processing_zone"].is_empty(), "elimination clears processing zone")
	assert_eq(int(p1b["resources"]["industry"]["capacity"]), 0)
	assert_eq(int(p1b["resources"]["industry"]["available"]), 0)
	assert_true(_events_of_type(concede.get("events", []), "resource_capacity_lost").is_empty())
	assert_eq(str(engine2.state.card_instances[str(unit_b)].get("zone", "")), "eliminated")
	assert_eq(int(engine2.state.get_player(1)["resources"]["military"]["capacity"]), 1, "opponent unaffected")


func test_content_runtime_preserves_processed_effect_fields() -> void:
	var directive_def := {
		"id": "dir_runtime_processed",
		"name": "Runtime Processed",
		"type": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Move processed cards.",
		"abilities":
		[
			{
				"kind": "activated",
				"timing": "development",
				"effects":
				[
					{"op": "reclaim_processed", "count": 1, "destination": "battlefield", "faction": "industry"},
					{
						"op": "move_from_processing",
						"destination": "graveyard",
						"target": {"scope": "opposing_processed"},
					},
				],
			}
		],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(directive_def)
	var runtime_effects: Array = runtime.get("effects", [])
	assert_eq(runtime_effects.size(), 2)
	assert_eq(str((runtime_effects[0] as Dictionary).get("op", "")), "reclaim_processed")
	assert_eq(str((runtime_effects[0] as Dictionary).get("destination", "")), "battlefield")
	assert_eq(str((runtime_effects[1] as Dictionary).get("destination", "")), "graveyard")
	assert_eq(
		str(((runtime_effects[1] as Dictionary).get("target", {}) as Dictionary).get("scope", "")), "opposing_processed"
	)
	var keyword_def := {
		"ability_template":
		{
			"kind": "triggered",
			"name": "Reclaim {amount}",
			"trigger": "processing_left",
			"effects": [{"op": "reclaim_processed", "count": "{amount}", "destination": "hand"}],
		}
	}
	var expanded: Dictionary = ContentRuntimeScript.expand_keyword_ability(keyword_def, 2)
	var expanded_effects: Array = expanded.get("effects", [])
	assert_eq(int((expanded_effects[0] as Dictionary).get("count", 0)), 2)
	assert_eq(str((expanded_effects[0] as Dictionary).get("destination", "")), "hand")


func test_scenario_probe_seeds_processed_cards() -> void:
	var engine := _new_engine()
	_to_development(engine)
	ScenarioProbeScript._bump_resources(engine)
	ScenarioProbeScript._setup_targets(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 21, "seeded processed card adds capacity")
	assert_eq(int(p2["resources"]["military"]["capacity"]), 21)
	assert_eq((p1["zones"]["processing_zone"] as Array).size(), 1)
	assert_eq((p2["zones"]["processing_zone"] as Array).size(), 1)
	var p1_proc_id := int(p1["zones"]["processing_zone"][0])
	var p1_proc: Dictionary = engine.state.card_instances[str(p1_proc_id)]
	assert_eq(str(p1_proc.get("processed_faction", "")), "industry")
	assert_true(bool(p1_proc.get("face_up", false)))
	_inject_directive(engine, 0, "dir_reclaim", ["industry"], [{"op": "reclaim_processed", "destination": "hand"}])
	var result := _play_directive(engine, 0, "dir_reclaim")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 20)
	assert_true((p1["zones"]["processing_zone"] as Array).is_empty())
	assert_eq(_events_of_type(result.get("events", []), "card_reclaimed").size(), 1)


func test_heuristic_bot_scores_and_targets_processed_moves() -> void:
	var engine := _new_engine()
	_to_development(engine)
	_seed_processed(engine, 0, "own_proc", ["industry"], "industry")
	var opp_id := _seed_processed(engine, 1, "opp_proc", ["military"], "military")
	_inject_directive(
		engine,
		0,
		"dir_move",
		["industry"],
		[{"op": "move_from_processing", "destination": "graveyard", "target": {"scope": "any_processed"}}],
	)
	var view: Dictionary = engine.get_player_view(0)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	HeuristicBotScript.choose_action(view, legal, 0)
	var scored_legal: Array = []
	for raw_action in legal:
		if not (raw_action is Dictionary):
			continue
		var action_type := str((raw_action as Dictionary).get("type", ""))
		if action_type in ["play_directive", "end_phase"]:
			scored_legal.append(raw_action)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view, scored_legal, 0)
	assert_eq(str(chosen.get("type", "")), "play_directive")
	var targets: Array = (chosen.get("payload", {}) as Dictionary).get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(
		int((targets[0] as Dictionary).get("instance_id", -1)),
		opp_id,
		"bot prefers moving the opponent's processed card to the graveyard"
	)

	var engine2 := _new_engine()
	_to_development(engine2)
	var own_id := _seed_processed(engine2, 0, "own_proc", ["industry"], "industry")
	_inject_directive(
		engine2,
		0,
		"dir_reclaim",
		["industry"],
		[{"op": "reclaim_processed", "destination": "hand"}],
	)
	var view2: Dictionary = engine2.get_player_view(0)
	var legal2: Array = LegalActionsScript.list_legal_actions(engine2)
	HeuristicBotScript.choose_action(view2, legal2, 0)
	var scored_legal2: Array = []
	for raw_action2 in legal2:
		if not (raw_action2 is Dictionary):
			continue
		var action_type2 := str((raw_action2 as Dictionary).get("type", ""))
		if action_type2 in ["play_directive", "end_phase"]:
			scored_legal2.append(raw_action2)
	var chosen2: Dictionary = HeuristicBotScript.choose_action(view2, scored_legal2, 0)
	assert_eq(str(chosen2.get("type", "")), "play_directive", "bot plays a positive reclaim directive")
	var reclaim_targets: Array = (chosen2.get("payload", {}) as Dictionary).get("targets", [])
	assert_true(reclaim_targets.is_empty(), "reclaim_processed is non-targeted")
	assert_true(own_id > 0)
