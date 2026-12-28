class_name ScenarioProbeHooks
extends RefCounted
## Deterministic RESET-17A library-hook probes: player counters, Debt/Ward/Pin,
## lose_life vs damage, and the canonical Start pipeline. Exercises canonical
## events used by the hooks without depending on card content.

const GameEngineScript = preload("res://src/core/engine.gd")

const PLAYER_SEAT := 0
const OPPONENT_SEAT := 1


static func run() -> Dictionary:
	var errors: Array = []
	var exercised_events: Array = []
	var engine = _reset_engine()
	if engine == null:
		return {"ok": false, "errors": [{"error": "ENGINE_SETUP_FAILED"}], "events_exercised": []}
	var start_result: Dictionary = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "start_match", "payload": {}}
	)
	if not bool(start_result.get("ok", false)):
		errors.append({"error": "START_MATCH_FAILED"})
	_end_phase(engine, 0)
	_end_phase(engine, 0)
	if int(engine.state.phase) != GameState.Phase.DEVELOPMENT:
		errors.append({"error": "NOT_IN_DEVELOPMENT"})
	var events: Array = []
	var p1: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var p2: Dictionary = engine.state.get_player(OPPONENT_SEAT)
	_collect_events(events, exercised_events)
	# Player counters: debt (cap 2, cleared at S7), ward, command, leverage (cap 6 + overflow).
	var debt := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "debt", "amount": 2, "target": {"scope": "any_opponent"}},
		{},
		events,
		{"seat": OPPONENT_SEAT}
	)
	if not bool(debt.get("ok", false)) or DerivedState.get_player_counter(p2, "debt") != 2:
		errors.append({"error": "DEBT_ADD_FAILED"})
	# Keep primary capacity at 0 before the initiative bonus so S7 partially pays
	# 1 of 2 Debt and exercises both debt_paid and debt_unpaid/clears-all.
	p2["resources"]["military"] = {"capacity": 0, "available": 0}
	var ward := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "ward", "amount": 3, "target": {"scope": "any_opponent"}},
		{},
		events,
		{"seat": OPPONENT_SEAT}
	)
	if not bool(ward.get("ok", false)) or DerivedState.get_player_counter(p2, "ward") != 3:
		errors.append({"error": "WARD_ADD_FAILED"})
	var command := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "command", "amount": 2, "target": {"scope": "self"}},
		{},
		events,
		{"seat": PLAYER_SEAT}
	)
	if not bool(command.get("ok", false)) or DerivedState.get_player_counter(p1, "command") != 2:
		errors.append({"error": "COMMAND_ADD_FAILED"})
	var leverage := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "leverage", "amount": 7, "target": {"scope": "self"}},
		{},
		events,
		{"seat": PLAYER_SEAT}
	)
	if not bool(leverage.get("ok", false)) or DerivedState.get_player_counter(p1, "leverage") != 6:
		errors.append({"error": "LEVERAGE_CAP_FAILED"})
	# Ward absorbs damage before life loss, but lose_life bypasses Ward.
	EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "deal_damage", "amount": 2, "target": {"scope": "any_opponent"}},
		{},
		events,
		{"seat": OPPONENT_SEAT}
	)
	if int(p2.get("life", 0)) != 24 or DerivedState.get_player_counter(p2, "ward") != 1:
		errors.append({"error": "WARD_ABSORB_FAILED"})
	EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "lose_life", "amount": 1, "target": {"scope": "any_opponent"}},
		{},
		events,
		{"seat": OPPONENT_SEAT}
	)
	if int(p2.get("life", 0)) != 23 or DerivedState.get_player_counter(p2, "ward") != 1:
		errors.append({"error": "LOSE_LIFE_BYPASS_FAILED"})
	# Pin a P2 unit and confirm S5 clears it.
	var unit_id := _spawn_unit(engine, OPPONENT_SEAT)
	var pin := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_status", "status": "pinned", "target": {"scope": "opposing_unit"}},
		{},
		events,
		{"instance_id": unit_id}
	)
	if (
		not bool(pin.get("ok", false))
		or not DerivedState.has_status(engine.state.card_instances[str(unit_id)], "pinned")
	):
		errors.append({"error": "PIN_FAILED"})
	_collect_events(events, exercised_events)
	# Advance to P2's Start (S1-S9): DEV->COMBAT->POST->END->P2 START.
	_end_phase(engine, 0)
	_end_phase(engine, 0)
	_end_phase(engine, 0)
	var start_events: Array = []
	var end_result: Dictionary = engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
	)
	if end_result.get("events", null) is Array:
		start_events = end_result.get("events", [])
	events = start_events
	_collect_events(events, exercised_events)
	if int(engine.state.active_seat) != OPPONENT_SEAT:
		errors.append({"error": "TURN_DID_NOT_ADVANCE"})
	if DerivedState.get_player_counter(p2, "ward") != 0:
		errors.append({"error": "WARD_DID_NOT_EXPIRE"})
	if int(p2.get("life", 0)) != 22:
		errors.append({"error": "DEBT_UNPAID_LIFE_MISMATCH"})
	if DerivedState.get_player_counter(p2, "debt") != 0:
		errors.append({"error": "DEBT_DID_NOT_CLEAR"})
	if int((p2.get("resources", {}) as Dictionary)["military"]["capacity"]) != 1:
		errors.append({"error": "INITIATIVE_BONUS_MISSING"})
	if DerivedState.has_status(engine.state.card_instances[str(unit_id)], "pinned"):
		errors.append({"error": "PIN_NOT_CLEARED"})
	var event_types := _event_types(events)
	for required_event in [
		"debt_added",
		"debt_paid",
		"debt_unpaid",
		"ward_absorbed",
		"ward_expired",
		"life_lost",
		"status_added",
		"status_removed",
		"resource_capacity_gained",
	]:
		if not event_types.has(required_event) and not exercised_events.has(required_event):
			errors.append({"error": "MISSING_EVENT:%s" % required_event})
	if not _has_event(event_types, "leverage_overflow") and not exercised_events.has("leverage_overflow"):
		errors.append({"error": "MISSING_EVENT:leverage_overflow"})
	exercised_events.sort()
	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"events_exercised": exercised_events,
		"event_total": exercised_events.size(),
	}


static func _reset_engine():
	var deck: Array = []
	for i in range(10):
		(
			deck
			. append(
				{
					"card_id": "probe_unit_%d" % i,
					"name": "Probe Unit",
					"kind": "unit",
					"factions": ["industry"],
					"cost": {"generic": 0, "pips": {}},
					"power": 1,
					"toughness": 2,
				}
			)
		)
	var p2_deck: Array = []
	for i in range(10):
		(
			p2_deck
			. append(
				{
					"card_id": "probe_mil_%d" % i,
					"name": "Probe Mil",
					"kind": "unit",
					"factions": ["military"],
					"cost": {"generic": 0, "pips": {}},
					"power": 1,
					"toughness": 2,
				}
			)
		)
	var config := {
		"match_id": "probe_hooks",
		"seed": 1701,
		"first_player_seat": 0,
		"rules_mode": "reset",
		"starting_life": 24,
		"second_player_bonus_capacity_turns": 1,
		"second_player_first_turn_extra_draw": 0,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}
	return GameEngineScript.create_match(config)


static func _spawn_unit(engine, seat: int) -> int:
	var config := {
		"card_id": "probe_spawn",
		"name": "Probe Spawn",
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
	}
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


static func _end_phase(engine, seat: int) -> void:
	engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": seat, "type": "end_phase", "payload": {}}
	)


static func _collect_events(events: Array, out: Array) -> void:
	for raw in events:
		if raw is Dictionary:
			var event_type := str((raw as Dictionary).get("type", ""))
			if event_type != "" and not out.has(event_type):
				out.append(event_type)


static func _event_types(events: Array) -> Array:
	var out: Array = []
	_collect_events(events, out)
	return out


static func _has_event(event_types: Array, event_id: String) -> bool:
	return event_types.has(event_id)
