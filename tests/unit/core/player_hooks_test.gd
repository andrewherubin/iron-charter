extends "res://tests/framework/test_case.gd"
## RESET-17A: player counter hooks, Debt, Ward, Pin, lose_life vs damage,
## Start S1-S9 pipeline, initiative/starting-life format config, elimination
## cleanup, hidden-info projection, telemetry, and legacy isolation.

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const ScenarioProbeHooksScript = preload("res://src/sim/scenario_probe_hooks.gd")

const FACTIONS := ["industry", "military", "commerce", "government", "underworld"]


func _unit_def(card_id: String, faction: String, power: int = 1, toughness: int = 1) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
	}


func _fill_deck(faction: String, count: int = 12, prefix: String = "u") -> Array:
	var out: Array = []
	for i in range(count):
		out.append(_unit_def("%s_%s_%d" % [faction, prefix, i], faction))
	return out


func _player_entry(name: String, faction: String, extra: Dictionary = {}) -> Dictionary:
	var p := {
		"name": name,
		"primary_faction": faction,
		"deck_config": _fill_deck(faction),
	}
	for key in extra.keys():
		p[key] = extra[key]
	return p


func _engine(
	player_extras: Array = [{}, {}], config_extra: Dictionary = {}, factions: Array = ["industry", "military"]
) -> GameEngine:
	var players: Array = []
	for i in range(factions.size()):
		var extra: Dictionary = player_extras[i] if i < player_extras.size() else {}
		players.append(_player_entry("P%d" % (i + 1), str(factions[i]), extra))
	var config := {
		"match_id": "player_hooks",
		"seed": 1701,
		"first_player_seat": 0,
		"rules_mode": "reset",
		"starting_life": 24,
		"second_player_bonus_capacity_turns": 0,
		"second_player_first_turn_extra_draw": 0,
		"players": players,
	}
	for key in config_extra.keys():
		config[key] = config_extra[key]
	return GameEngineScript.create_match(config)


func _legacy_engine(player_extras: Array = [{}, {}]) -> GameEngine:
	var p1 := _player_entry("P1", "industry", player_extras[0])
	var p2 := _player_entry("P2", "military", player_extras[1])
	var config := {
		"match_id": "legacy_hooks",
		"seed": 1701,
		"first_player_seat": 0,
		"players": [p1, p2],
	}
	return GameEngineScript.create_match(config)


func _action(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	return engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": actor, "type": action_type, "payload": payload}
	)


func _require_ok(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	var result := _action(engine, actor, action_type, payload)
	assert_true(result.get("ok", false), "%s should succeed: %s" % [action_type, str(result)])
	return result


func _start_match(engine) -> Dictionary:
	return _require_ok(engine, 0, "start_match")


func _to_development(engine) -> void:
	_start_match(engine)
	_require_ok(engine, int(engine.state.active_seat), "end_phase")
	_require_ok(engine, int(engine.state.active_seat), "end_phase")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.DEVELOPMENT)


func _finish_turn(engine) -> Array:
	var seat := int(engine.state.active_seat)
	var all_events: Array = []
	var guard := 0
	while not engine.state.game_over and int(engine.state.active_seat) == seat and guard < 8:
		var result := _action(engine, seat, "end_phase")
		assert_true(result.get("ok", false), "end_phase failed: %s" % str(result))
		for ev in result.get("events", []):
			all_events.append(ev)
		guard += 1
	assert_true(guard < 8, "turn did not finish")
	return all_events


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _first_event(events: Array, event_type: String) -> Dictionary:
	var matches := _events_of_type(events, event_type)
	return matches[0] if not matches.is_empty() else {}


func _event_index(events: Array, event_type: String) -> int:
	for i in range(events.size()):
		if events[i] is Dictionary and str((events[i] as Dictionary).get("type", "")) == event_type:
			return i
	return -1


func _payload(event: Dictionary) -> Dictionary:
	var raw = event.get("payload", {})
	return raw if raw is Dictionary else {}


func _spawn_battlefield(engine, seat: int, config: Dictionary, ready: bool = true, sick: bool = false) -> int:
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = not ready
	card["summoning_sick"] = sick
	card["damage"] = 0
	return iid


func _add_counter_effect(
	engine, actor: int, counter: String, amount: int, scope: String, target: Dictionary, events: Array
) -> Dictionary:
	return EffectExecutor.apply_effect(
		engine,
		actor,
		{"op": "add_counter", "counter": counter, "amount": amount, "target": {"scope": scope}},
		{},
		events,
		target
	)


# ---------------------------------------------------------------------------
# Debt v2 (D-02 revised 2026-12-28: cap 2, one-shot cleared at Start S7)
# ---------------------------------------------------------------------------


func test_debt_v2_full_pay_clears_no_life_loss() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 2, "available": 0}
	p2["resources"]["commerce"] = {"capacity": 3, "available": 3}
	p2["resources"]["generic"] = {"capacity": 5, "available": 5}
	var add_events: Array = []
	var added := _add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, add_events)
	assert_true(bool(added.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 2)
	assert_eq(_events_of_type(add_events, "debt_added").size(), 1)
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.START)
	assert_true(engine.state.pending_decision.is_empty(), "S7 must not prompt")
	assert_true(engine.state.pending_decisions.is_empty(), "S7 must not create a decision")
	assert_true(engine.state.pending_triggers.is_empty(), "S7 triggers resolve without prompt")
	assert_eq(int(p2["resources"]["military"]["available"]), 0, "primary available paid 2 of 2")
	assert_eq(int(p2["resources"]["generic"]["available"]), 5, "generic never pays Debt")
	assert_eq(int(p2["resources"]["commerce"]["available"]), 3, "secondary resources never pay Debt")
	assert_eq(int(p2["life"]), 24, "fully paid Debt causes no life loss")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "all Debt clears after S7 collection")
	assert_eq(int(p2.get("debt", -1)), 0, "legacy scalar alias clears with Debt")
	var paid_events := _events_of_type(events, "debt_paid")
	assert_eq(paid_events.size(), 1, "at most one debt_paid per payer per S7")
	assert_eq(_events_of_type(events, "debt_unpaid").size(), 0, "fully paid Debt emits no debt_unpaid")
	assert_eq(_events_of_type(events, "life_lost").size(), 0, "fully paid Debt causes no life loss")
	assert_eq(int(_payload(paid_events[0]).get("amount", 0)), 2)
	assert_eq(int(_payload(paid_events[0]).get("context", {}).get("remaining_debt", -1)), 0)
	assert_eq(_events_of_type(events, "counter_removed").size(), 0, "S7 Debt clear emits no counter_removed")


func test_debt_v2_partial_pay_life_loss_then_clears() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 1, "available": 0}
	var add_events: Array = []
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, add_events)
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p2["resources"]["military"]["available"]), 0, "primary available paid 1 of 2")
	assert_eq(int(p2["life"]), 23, "1 unpaid Debt caused 1 life loss")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "paid and unpaid Debt both clear at S7")
	assert_eq(int(p2.get("debt", -1)), 0)
	var paid_events := _events_of_type(events, "debt_paid")
	var unpaid_events := _events_of_type(events, "debt_unpaid")
	var lost_events := _events_of_type(events, "life_lost")
	assert_eq(paid_events.size(), 1, "at most one debt_paid per payer per S7")
	assert_eq(unpaid_events.size(), 1, "at most one debt_unpaid per payer per S7")
	assert_eq(lost_events.size(), 1, "one life_lost event for unpaid Debt")
	assert_eq(int(_payload(paid_events[0]).get("amount", 0)), 1)
	assert_eq(int(_payload(unpaid_events[0]).get("amount", 0)), 1)
	assert_eq(str(_payload(lost_events[0]).get("cause", "")), "debt")
	var unpaid_ctx: Dictionary = _payload(unpaid_events[0]).get("context", {})
	assert_eq(int(unpaid_ctx.get("total_debt", -1)), 2)
	assert_eq(int(unpaid_ctx.get("remaining_debt", -1)), 0, "unpaid Debt does not persist")
	assert_true(_event_index(events, "debt_paid") < _event_index(events, "debt_unpaid"))
	assert_true(_event_index(events, "debt_unpaid") < _event_index(events, "life_lost"))
	# Next turn Start has no Debt to collect and causes no further life loss.
	var before_next_p2_start := engine.event_log.size()
	_finish_turn(engine)
	_finish_turn(engine)
	var later_events: Array = engine.event_log.slice(before_next_p2_start)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0)
	assert_eq(int(p2["life"]), 23, "cleared Debt causes no later life loss")
	assert_eq(_events_of_type(later_events, "debt_paid").size(), 0)
	assert_eq(_events_of_type(later_events, "debt_unpaid").size(), 0)
	assert_eq(_events_of_type(later_events, "life_lost").size(), 0)


func test_debt_v2_zero_available_life_loss_then_clears() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 0, "available": 0}
	var add_events: Array = []
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, add_events)
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p2["life"]), 22, "2 unpaid Debt caused 2 life loss")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "unpaid Debt clears after S7 collection")
	assert_eq(int(p2["resources"]["military"]["available"]), 0)
	assert_eq(_events_of_type(events, "debt_paid").size(), 0, "zero available primary pays no Debt")
	var unpaid := _events_of_type(events, "debt_unpaid")
	assert_eq(unpaid.size(), 1)
	assert_eq(int(_payload(unpaid[0]).get("amount", 0)), 2)
	var lost := _events_of_type(events, "life_lost")
	assert_eq(lost.size(), 1)
	assert_eq(str(_payload(lost[0]).get("cause", "")), "debt")
	assert_eq(int(_payload(lost[0]).get("amount", 0)), 2)
	# Next P2 Start does not repeat the penalty.
	var before_next_p2_start := engine.event_log.size()
	_finish_turn(engine)
	_finish_turn(engine)
	var later_events: Array = engine.event_log.slice(before_next_p2_start)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p2["life"]), 22)
	assert_eq(_events_of_type(later_events, "debt_unpaid").size(), 0)
	assert_eq(_events_of_type(later_events, "life_lost").size(), 0)


func test_debt_v2_cap_overflow_self_debt_and_card_payment() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	var events: Array = []
	var first := _add_counter_effect(engine, 0, "debt", 1, "any_opponent", {"seat": 1}, events)
	assert_true(bool(first.get("ok", false)))
	assert_eq(int(first.get("after", -1)), 1)
	var second := _add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, events)
	assert_true(bool(second.get("ok", false)))
	assert_eq(int(second.get("added", -1)), 1, "cap 2 clamps gain")
	assert_eq(int(second.get("overflow", -1)), 1, "excess Debt is ignored")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 2)
	var overflow_events := _events_of_type(events, "debt_overflow")
	assert_eq(overflow_events.size(), 1)
	assert_eq(int(_payload(overflow_events[0]).get("amount", 0)), 1)
	assert_eq(_events_of_type(events, "life_lost").size(), 0, "overflow never converts to life loss")
	var debt_added := _events_of_type(events, "debt_added")
	assert_eq(debt_added.size(), 2, "one debt_added per effect that adds Debt")
	assert_eq(int(_payload(debt_added[1]).get("amount", 0)), 1, "debt_added reports amount added")
	# At cap 2, further Debt is ignored and logged without a debt_added event.
	var third := _add_counter_effect(engine, 0, "debt", 1, "any_opponent", {"seat": 1}, events)
	assert_true(bool(third.get("ok", false)))
	assert_eq(int(third.get("added", -1)), 0, "Debt at cap 2 adds nothing")
	assert_eq(int(third.get("overflow", -1)), 1)
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 2)
	assert_eq(_events_of_type(events, "debt_added").size(), 2)
	assert_eq(_events_of_type(events, "debt_overflow").size(), 2)
	assert_eq(int(_payload(_events_of_type(events, "debt_overflow")[1]).get("amount", 0)), 1)
	# Self-Debt is legal when directed at self.
	var p1: Dictionary = engine.state.get_player(0)
	var self_events: Array = []
	var self_add := _add_counter_effect(engine, 0, "debt", 2, "self", {}, self_events)
	assert_true(bool(self_add.get("ok", false)), "self-Debt allowed")
	assert_eq(DerivedState.get_player_counter(p1, "debt"), 2)
	assert_eq(int(_payload(_first_event(self_events, "debt_added")).get("target_seat", -1)), 0)
	# Card-driven Debt payment via remove_counter emits debt_paid and clears all 2.
	var pay_events: Array = []
	var pay := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "remove_counter", "counter": "debt", "amount": 2, "target": {"scope": "any_opponent"}},
		{},
		pay_events,
		{"seat": 1}
	)
	assert_true(bool(pay.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "card payment reduced Debt")
	assert_eq(_events_of_type(pay_events, "debt_paid").size(), 1)
	assert_eq(int(_payload(_first_event(pay_events, "debt_paid")).get("amount", -1)), 2)
	assert_eq(int(_payload(_first_event(pay_events, "debt_paid")).get("context", {}).get("remaining_debt", -1)), 0)
	assert_eq(_events_of_type(pay_events, "life_lost").size(), 0, "card Debt payment is not damage/life loss")


func test_debt_lethal_at_s7_and_elimination_cleanup() -> void:
	# E-01/E-23: active player at life <= unpaid Debt is eliminated in S7; turn ends
	# before S8 start triggers and eliminated player counters are removed.
	var engine := _engine([{}, {"life": 1}])
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 1, "available": 0}
	var setup_events: Array = []
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "ward", 2, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "command", 5, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "leverage", 4, "any_opponent", {"seat": 1}, setup_events)
	assert_eq(int(p2["life"]), 1)
	var events := _finish_turn(engine)
	assert_true(engine.state.game_over, "2-player game ends when opponent eliminated in S7")
	assert_eq(int(engine.state.winner_seat), 0)
	assert_eq(int(p2.get("status", -1)), GameStateScript.PlayerStatus.ELIMINATED)
	assert_eq(int(p2["life"]), 0)
	assert_eq(_events_of_type(events, "debt_paid").size(), 1)
	assert_eq(int(_payload(_first_event(events, "debt_paid")).get("amount", 0)), 1)
	var unpaid := _events_of_type(events, "debt_unpaid")
	assert_eq(unpaid.size(), 1)
	assert_eq(int(_payload(unpaid[0]).get("amount", 0)), 1)
	var lost := _events_of_type(events, "life_lost")
	assert_eq(lost.size(), 1)
	assert_eq(str(_payload(lost[0]).get("cause", "")), "debt")
	assert_eq(int(_payload(lost[0]).get("amount", 0)), 1)
	var turn_started_events := _events_of_type(events, "turn_started")
	assert_eq(turn_started_events.size(), 0, "S8 turn_started does not run if active eliminated at S7")
	# Elimination cleanup removes Debt/Ward/Command/Leverage and resources.
	assert_eq(int(DerivedState.get_player_counters(p2).size()), 0, "player counters removed on elimination")
	for counter_id in ["debt", "ward", "command", "leverage", "shield"]:
		assert_eq(DerivedState.get_player_counter(p2, counter_id), 0)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 0)
	assert_eq(int(p2["resources"]["generic"]["capacity"]), 0)
	# Ward expired at S6 before Debt collection and never absorbed Debt.
	assert_true(_event_index(events, "ward_expired") < _event_index(events, "debt_unpaid"))


func test_debt_v2_clears_to_zero_and_serialization_replay_deterministic() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 1, "available": 0}
	var events: Array = []
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, events)
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), engine.state.state_hash(), "Debt snapshot round-trips")
	var events_a := _finish_turn(engine)
	var events_b := _finish_turn(restored)
	assert_eq(engine.state.state_hash(), restored.state.state_hash(), "Debt collection replay is deterministic")
	assert_eq(events_a.size(), events_b.size(), "Debt collection event sequences match")
	for counter_id in ["debt"]:
		assert_eq(DerivedState.get_player_counter(p2, counter_id), 0)
	assert_eq(int(p2.get("debt", -1)), 0)
	assert_eq(int(p2.get("counters", {}).get("debt", 0)), 0)
	assert_eq(int(p2["life"]), 23)
	assert_eq(_events_of_type(events_a, "debt_paid").size(), 1)
	assert_eq(_events_of_type(events_a, "debt_unpaid").size(), 1)
	assert_eq(_events_of_type(events_a, "life_lost").size(), 1)


func test_elimination_cleanup_ffa_pending_decisions_and_clean_next_start() -> void:
	var engine := _engine([{}, {}, {}], {"third_player": true}, ["industry", "military", "commerce"])
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	var setup_events: Array = []
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "ward", 2, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "command", 3, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "leverage", 4, "any_opponent", {"seat": 1}, setup_events)
	engine.state.pending_decisions = [
		{"decision_id": 1, "kind": "confirm", "seat": 1},
		{"decision_id": 2, "kind": "confirm", "seat": 2},
	]
	engine.state.pending_decision = {
		"type": "combat",
		"step": "blocks",
		"seat": 1,
		"attacker_seat": 1,
		"pending_defenders": [1, 2],
		"declarations": [],
	}
	engine.state.deferred_combat = {"type": "combat", "attacker_seat": 1}
	var elim_events: Array = []
	engine._eliminate_player(1, "test", elim_events)
	assert_false(engine.state.game_over, "3-player FFA continues")
	assert_eq(int(p2.get("status", -1)), GameStateScript.PlayerStatus.ELIMINATED)
	assert_eq(int(DerivedState.get_player_counters(p2).size()), 0)
	assert_eq(int(p2.get("debt", -1)), 0)
	assert_true((engine.state.pending_decisions as Array).size() == 1, "eliminated seat decisions discarded")
	assert_eq(int((engine.state.pending_decisions[0] as Dictionary).get("seat", -1)), 2)
	assert_true(engine.state.pending_decision.is_empty(), "pending combat involving eliminated seat discarded")
	assert_true(engine.state.deferred_combat.is_empty())
	engine.state.pending_decisions = []
	# Next living seat (P3) starts cleanly after P1's turn; P2 is skipped.
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 2, "eliminated seat skipped in turn order")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.START)
	assert_true(_events_of_type(events, "turn_started").size() >= 1)
	var p3: Dictionary = engine.state.get_player(2)
	assert_eq(int(p3["life"]), 24)
	assert_eq(DerivedState.get_player_counter(p3, "debt"), 0)
	assert_true(engine.state.pending_decision.is_empty())


# ---------------------------------------------------------------------------
# Ward (E-04, E-05)
# ---------------------------------------------------------------------------


func test_ward_absorbs_damage_only_and_stacks() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	var setup_events: Array = []
	_add_counter_effect(engine, 0, "ward", 2, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "ward", 3, "any_opponent", {"seat": 1}, setup_events)
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 5, "multiple Ward gains accumulate (uncapped)")
	# Effect damage to player is absorbed first; damage_dealt follows ward_absorbed.
	var events: Array = []
	var damage := EffectExecutor.apply_effect(
		engine, 0, {"op": "deal_damage", "amount": 3, "target": {"scope": "any_opponent"}}, {}, events, {"seat": 1}
	)
	assert_true(bool(damage.get("ok", false)))
	assert_eq(int(p2["life"]), 24, "Ward absorbs all 3 effect damage")
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 2)
	var absorbed := _events_of_type(events, "ward_absorbed")
	assert_eq(absorbed.size(), 1)
	assert_eq(int(_payload(absorbed[0]).get("amount", 0)), 3)
	assert_eq(int(_payload(absorbed[0]).get("ward_after", -1)), 2)
	var damage_events := _events_of_type(events, "damage_dealt")
	assert_eq(damage_events.size(), 1)
	assert_eq(int(_payload(damage_events[0]).get("ward_absorbed", -1)), 3)
	assert_true(_event_index(events, "ward_absorbed") < _event_index(events, "damage_dealt"))
	# lose_life bypasses Ward (effect and cost paths).
	var lose_events: Array = []
	var lose := EffectExecutor.apply_effect(
		engine, 0, {"op": "lose_life", "amount": 2, "target": {"scope": "any_opponent"}}, {}, lose_events, {"seat": 1}
	)
	assert_true(bool(lose.get("ok", false)))
	assert_eq(int(p2["life"]), 22, "lose_life reduces life directly")
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 2, "lose_life never absorbed by Ward")
	assert_eq(_events_of_type(lose_events, "ward_absorbed").size(), 0)
	var cost_loss := _payload(_first_event(lose_events, "life_lost"))
	assert_eq(str(cost_loss.get("cause", "")), "effect")
	var cost_events: Array = []
	var paid := CostManager.pay(engine, 1, [{"type": "lose_life", "amount": 1}], {}, cost_events, {})
	assert_true(bool(paid.get("ok", false)))
	assert_eq(int(p2["life"]), 21)
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 2, "lose_life cost bypasses Ward")
	assert_eq(str(_payload(_first_event(cost_events, "life_lost")).get("cause", "")), "cost")
	# Ward never absorbs damage dealt to units.
	var p2_unit := _spawn_battlefield(engine, 1, _unit_def("ward_target_unit", "military", 2, 3))
	var unit_events: Array = []
	var unit_damage := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "deal_damage", "amount": 2, "target": {"scope": "any_unit"}},
		{},
		unit_events,
		{"instance_id": p2_unit}
	)
	assert_true(bool(unit_damage.get("ok", false)))
	assert_eq(int(engine.state.card_instances[str(p2_unit)].get("damage", 0)), 2)
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 2, "Ward does not absorb unit damage")
	assert_eq(_events_of_type(unit_events, "ward_absorbed").size(), 0)


func test_ward_absorbs_combat_damage_and_expires_s6() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	var setup_events: Array = []
	_add_counter_effect(engine, 0, "ward", 2, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "ward", 3, "any_opponent", {"seat": 1}, setup_events)
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 5)
	var attacker := _spawn_battlefield(engine, 0, _unit_def("attacker", "industry", 6, 3))
	_require_ok(engine, 0, "end_phase")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.COMBAT)
	_require_ok(engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]})
	_require_ok(engine, 1, "skip_blocks")
	var resolve := _require_ok(engine, 0, "resolve_combat")
	var resolve_events: Array = resolve.get("events", [])
	assert_eq(int(p2["life"]), 23, "6 combat damage: 5 absorbed, 1 to life")
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 0)
	var absorbed := _events_of_type(resolve_events, "ward_absorbed")
	assert_eq(absorbed.size(), 1)
	assert_eq(int(_payload(absorbed[0]).get("amount", 0)), 5)
	var combat_damage := _payload(_first_event(resolve_events, "damage_dealt"))
	assert_eq(str(combat_damage.get("kind", "")), "combat")
	assert_eq(int(combat_damage.get("ward_absorbed", -1)), 5)
	assert_true(_event_index(resolve_events, "ward_absorbed") < _event_index(resolve_events, "damage_dealt"))
	# Gain Ward during this turn; it expires at the warded player's next Start S6.
	_add_counter_effect(engine, 0, "ward", 2, "any_opponent", {"seat": 1}, setup_events)
	# Ward expires at S6 of the warded player's next Start (before S7/S8).
	_require_ok(engine, 0, "end_phase")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	_require_ok(engine, 0, "end_phase")
	assert_eq(int(engine.state.phase), GameStateScript.Phase.END)
	var advance := _require_ok(engine, 0, "end_phase")
	assert_eq(int(engine.state.active_seat), 1)
	var start_events: Array = advance.get("events", [])
	var expired := _events_of_type(start_events, "ward_expired")
	assert_eq(expired.size(), 1)
	assert_eq(int(_payload(expired[0]).get("amount", 0)), 2)
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 0, "Ward expires at S6")
	assert_true(
		_event_index(start_events, "ward_expired") < _event_index(start_events, "turn_started"),
		"S6 expiry precedes S8 turn_started",
	)


func test_ward_expiry_order_before_debt_and_start_triggers() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 1, "available": 0}
	var setup_events: Array = []
	_add_counter_effect(engine, 0, "ward", 4, "any_opponent", {"seat": 1}, setup_events)
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, setup_events)
	var op_id: int = _spawn_battlefield(engine, 1, {})
	# Replace the spawned dummy with an operation that gains 1 life on turn_started.
	var op_card: Dictionary = engine.state.card_instances[str(op_id)]
	op_card["kind"] = "operation"
	op_card["card_id"] = "start_life_op"
	op_card["trigger"] = "turn_started"
	op_card["effects"] = [{"op": "gain_life", "amount": 1}]
	op_card["zone"] = "operation_zone"
	op_card["face_up"] = false
	var p2_zones: Dictionary = p2["zones"]
	p2_zones["battlefield"].erase(op_id)
	p2_zones["operation_zone"].append(op_id)
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 0)
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "S7 paid 1, unpaid 1 lost life, then all Debt cleared")
	assert_eq(int(p2["life"]), 24, "S7 unpaid 1 life loss, then S8 start trigger gained 1 life")
	assert_true(_event_index(events, "ward_expired") < _event_index(events, "debt_paid"))
	assert_true(_event_index(events, "debt_paid") < _event_index(events, "debt_unpaid"))
	assert_true(_event_index(events, "debt_unpaid") < _event_index(events, "life_lost"))
	assert_true(_event_index(events, "life_lost") < _event_index(events, "turn_started"))
	assert_true(_event_index(events, "turn_started") < _event_index(events, "operation_resolved"))


func test_ward_before_legacy_shield_guard_and_reset_isolation() -> void:
	# E-05: legacy Shield fixture stays isolated; if both exist, Ward absorbs first.
	var legacy := _legacy_engine()
	_to_development(legacy)
	var p1: Dictionary = legacy.state.get_player(0)
	DerivedState.set_player_counter(p1, "shield", 2)
	_add_counter_effect(legacy, 0, "ward", 1, "self", {}, [])
	var events: Array = []
	var applied := EffectExecutor.apply_damage_to_player(legacy, 0, 0, 2, events)
	assert_true(bool(applied.get("ok", false)))
	assert_eq(int(applied.get("ward_absorbed", -1)), 1, "Ward absorbs before legacy Shield")
	assert_eq(int(applied.get("shield_absorbed", -1)), 1, "legacy Shield absorbs remainder")
	assert_eq(int(p1["life"]), 30, "legacy 30-life baseline unchanged")
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 0)
	assert_eq(DerivedState.get_player_counter(p1, "shield"), 1, "legacy Shield has 1 remaining")
	var absorbed_events := _events_of_type(events, "ward_absorbed")
	assert_eq(absorbed_events.size(), 2)
	assert_eq(str(_payload(absorbed_events[0]).get("resource", "")), "ward")
	assert_eq(str(_payload(absorbed_events[1]).get("resource", "")), "shield")
	assert_eq(_events_of_type(events, "shield_absorbed").size(), 0, "legacy alias never emitted")
	# Reset mode rejects legacy gain_shield op and has no Shield state.
	var reset := _engine()
	_to_development(reset)
	var reset_events: Array = []
	var shield_result := EffectExecutor.apply_effect(reset, 0, {"op": "gain_shield", "amount": 2}, {}, reset_events)
	assert_false(bool(shield_result.get("ok", true)), "legacy Shield op isolated out of reset mode")
	assert_eq(str(shield_result.get("error", "")), "LEGACY_OP_IN_RESET")


# ---------------------------------------------------------------------------
# Pin / statuses
# ---------------------------------------------------------------------------


func test_pin_clears_at_s5_no_stack_and_on_leave() -> void:
	var engine := _engine()
	_to_development(engine)
	var unit_id := _spawn_battlefield(engine, 1, _unit_def("pin_target", "military", 2, 2))
	var card: Dictionary = engine.state.card_instances[str(unit_id)]
	var pin_events: Array = []
	var pin := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_status", "status": "pinned", "target": {"scope": "opposing_unit"}},
		{},
		pin_events,
		{"instance_id": unit_id}
	)
	assert_true(bool(pin.get("ok", false)))
	assert_true(DerivedState.has_status(card, DerivedState.STATUS_PINNED))
	assert_false(DerivedState.can_attack(card, 1))
	assert_false(DerivedState.can_block(card, 1))
	assert_eq(_events_of_type(pin_events, "status_added").size(), 1)
	assert_eq(str(_payload(_first_event(pin_events, "status_added")).get("status_id", "")), "pinned")
	var repin_events: Array = []
	EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_status", "status": "pinned", "target": {"scope": "opposing_unit"}},
		{},
		repin_events,
		{"instance_id": unit_id}
	)
	assert_eq(_events_of_type(repin_events, "status_added").size(), 0, "pin does not stack")
	# Pin clears at the controller's next Start S5.
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_false(DerivedState.has_status(card, DerivedState.STATUS_PINNED))
	var removed_events := _events_of_type(events, "status_removed")
	assert_eq(removed_events.size(), 1)
	assert_eq(str(_payload(removed_events[0]).get("reason", "")), "start_s5")
	assert_true(DerivedState.can_attack(card, 1))
	# Pin also clears when leaving the battlefield (bounce effect).
	_require_ok(engine, 1, "end_phase")
	_require_ok(engine, 1, "end_phase")
	var pin2_events: Array = []
	EffectExecutor.apply_effect(
		engine,
		1,
		{"op": "add_status", "status": "pinned", "target": {"scope": "friendly_unit"}},
		{},
		pin2_events,
		{"instance_id": unit_id}
	)
	assert_true(DerivedState.has_status(card, DerivedState.STATUS_PINNED))
	var leave_events: Array = []
	var bounced := EffectExecutor.apply_effect(
		engine,
		1,
		{"op": "return_to_hand", "target": {"scope": "friendly_unit"}},
		{},
		leave_events,
		{"instance_id": unit_id}
	)
	assert_true(bool(bounced.get("ok", false)))
	assert_false(DerivedState.has_status(card, DerivedState.STATUS_PINNED))
	var leave_removed := _events_of_type(leave_events, "status_removed")
	assert_eq(leave_removed.size(), 1)
	assert_eq(str(_payload(leave_removed[0]).get("reason", "")), "left_battlefield")


# ---------------------------------------------------------------------------
# Start pipeline, initiative, starting life, format config
# ---------------------------------------------------------------------------


func test_start_pipeline_s1_s9_order_and_s4_s5_resets() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["turn"]["has_processed"] = true
	p2["turn"]["doctrine_activated"] = true
	var p2_unit := _spawn_battlefield(engine, 1, _unit_def("sick_unit", "military", 2, 2), false, true)
	var p2_card: Dictionary = engine.state.card_instances[str(p2_unit)]
	EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_status", "status": "pinned", "target": {"scope": "opposing_unit"}},
		{},
		[],
		{"instance_id": p2_unit}
	)
	assert_true(DerivedState.has_status(p2_card, DerivedState.STATUS_PINNED))
	var events := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.START)
	assert_false(bool(p2["turn"]["has_processed"]), "S4 resets processing allowance")
	assert_false(bool(p2["turn"]["doctrine_activated"]), "S4 resets Doctrine allowance")
	assert_true(bool(p2_card.get("ready", false)), "S5 readies battlefield card")
	assert_false(bool(p2_card.get("committed", true)))
	assert_false(bool(p2_card.get("summoning_sick", true)), "S5 ends summoning sickness")
	assert_false(DerivedState.has_status(p2_card, DerivedState.STATUS_PINNED), "S5 clears Pin")
	# S1 phase_started comes first; S5 unit_ready/status_removed precede S8 turn_started.
	var start_event_idx := -1
	for i in range(events.size()):
		var ev: Dictionary = events[i]
		if str(ev.get("type", "")) == "phase_started" and str(_payload(ev).get("phase", "")) == "start":
			start_event_idx = i
			break
	assert_true(start_event_idx >= 0)
	assert_true(start_event_idx < _event_index(events, "status_removed"))
	assert_true(_event_index(events, "status_removed") < _event_index(events, "turn_started"))
	assert_true(_event_index(events, "unit_ready") < _event_index(events, "turn_started"))


func test_initiative_bonus_two_turns_and_removed_end_e3() -> void:
	var engine := _engine([{}, {}], {"second_player_bonus_capacity_turns": 2})
	_start_match(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p1["life"]), 24, "reset format default starting life 24")
	assert_eq(int(p2["life"]), 24)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "first player gets no initiative bonus")
	# P2 turn 1 (turn 2): S3 adds +1 capacity and +1 available.
	var events_turn2 := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 2, "initiative +1 temporary capacity")
	assert_eq(int(p2["resources"]["military"]["available"]), 2, "initiative +1 available")
	var cap_gain := _events_of_type(events_turn2, "resource_capacity_gained")
	assert_true(cap_gain.size() >= 1)
	assert_eq(str(_payload(cap_gain[0]).get("source_kind", "")), "initiative")
	var cap_ctx: Dictionary = _payload(cap_gain[0]).get("context", {})
	assert_eq(str(cap_ctx.get("resource", "")), "military")
	# End E3 removes temporary bonus.
	_finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1, "E3 removes temporary capacity")
	# P2 turn 2 gets the bonus again, then E3 removes it.
	_finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 2)
	_finish_turn(engine)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1)
	# P2 turn 3: no bonus (only first two turns).
	var events_turn6 := _finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1, "no initiative bonus after N turns")
	for ev in _events_of_type(events_turn6, "resource_capacity_gained"):
		assert_true(str(_payload(ev).get("source_kind", "")) != "initiative")
	var all_initiative := 0
	for raw in engine.event_log:
		if (
			raw is Dictionary
			and str((raw as Dictionary).get("type", "")) == "resource_capacity_gained"
			and str(_payload(raw).get("source_kind", "")) == "initiative"
		):
			all_initiative += 1
	assert_eq(all_initiative, 2, "initiative applied exactly twice")


func test_starting_life_initiative_zero_and_extra_draw_config() -> void:
	var life26 := _engine([{}, {}], {"starting_life": 26, "second_player_bonus_capacity_turns": 0})
	_start_match(life26)
	assert_eq(int(life26.state.get_player(0)["life"]), 26)
	assert_eq(int(life26.state.get_player(1)["life"]), 26)
	assert_eq(int(life26.state.get_player(1)["resources"]["military"]["capacity"]), 1)
	var extra := _engine([{}, {}], {"second_player_bonus_capacity_turns": 0, "second_player_first_turn_extra_draw": 1})
	_start_match(extra)
	_finish_turn(extra)
	assert_eq(int(extra.state.active_seat), 1)
	assert_eq(extra.state.get_player(1)["zones"]["hand"].size(), 5, "opening hand before draw")
	_require_ok(extra, 1, "end_phase")
	assert_eq(int(extra.state.phase), GameStateScript.Phase.DRAW)
	assert_eq(
		extra.state.get_player(1)["zones"]["hand"].size(),
		7,
		"format extra first-turn draw grants one additional card",
	)
	var drawn := _events_of_type(extra.event_log, "card_drawn")
	var initiative_drawn := false
	for ev in drawn:
		if str(_payload(ev).get("context", {}).get("source", "")) == "initiative":
			initiative_drawn = true
	assert_true(initiative_drawn)
	# Legacy formats keep 30 life and ignore reset-only format fields.
	var legacy := _legacy_engine()
	_start_match(legacy)
	assert_eq(int(legacy.state.get_player(0)["life"]), 30)
	assert_eq(str(legacy.state.rules_mode), "legacy")
	var legacy_extra := _legacy_engine()
	legacy_extra = (
		GameEngineScript
		. create_match(
			{
				"match_id": "legacy_ignores_reset_fields",
				"seed": 1,
				"rules_mode": "legacy",
				"starting_life": 24,
				"second_player_bonus_capacity_turns": 2,
				"players":
				[
					{"name": "P1", "primary_faction": "industry", "deck_config": _fill_deck("industry")},
					{"name": "P2", "primary_faction": "military", "deck_config": _fill_deck("military")},
				],
			}
		)
	)
	_start_match(legacy_extra)
	assert_eq(int(legacy_extra.state.get_player(0)["life"]), 30, "legacy keeps 30 life")
	assert_eq(int(legacy_extra.state.get_player(1)["life"]), 30)
	_finish_turn(legacy_extra)
	assert_eq(int(legacy_extra.state.active_seat), 1)
	assert_eq(int(legacy_extra.state.get_player(1)["resources"]["military"]["capacity"]), 1)


# ---------------------------------------------------------------------------
# Player counters, PlayerView, telemetry, determinism, probes
# ---------------------------------------------------------------------------


func test_player_counter_caps_ops_spend_and_overflow_events() -> void:
	var engine := _engine()
	_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var events: Array = []
	var cmd := _add_counter_effect(engine, 0, "command", 7, "self", {}, events)
	assert_true(bool(cmd.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(p1, "command"), 5, "Command cap 5")
	assert_eq(int(cmd.get("overflow", -1)), 2)
	assert_eq(_events_of_type(events, "counter_added").size(), 1)
	assert_eq(int(_payload(_first_event(events, "counter_added")).get("overflow", -1)), 2)
	var lev := _add_counter_effect(engine, 0, "leverage", 8, "self", {}, events)
	assert_true(bool(lev.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 6, "Leverage cap 6")
	assert_eq(_events_of_type(events, "leverage_overflow").size(), 1)
	assert_eq(int(_payload(_first_event(events, "leverage_overflow")).get("amount", 0)), 2)
	# spend_counter cost integration is atomic and emits counter_removed reason cost.
	var cost_events: Array = []
	var paid := CostManager.pay(
		engine, 0, [{"type": "spend_counter", "counter": "command", "amount": 2}], {}, cost_events, {}
	)
	assert_true(bool(paid.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(p1, "command"), 3)
	var removed := _events_of_type(cost_events, "counter_removed")
	assert_eq(removed.size(), 1)
	assert_eq(str(_payload(removed[0]).get("reason", "")), "cost")
	var hash_before := engine.state.state_hash()
	var too_much := CostManager.pay(
		engine, 0, [{"type": "spend_counter", "counter": "leverage", "amount": 7}], {}, [], {}
	)
	assert_false(bool(too_much.get("ok", true)), "spend_counter requires full amount")
	assert_eq(engine.state.state_hash(), hash_before, "failed spend_counter leaves state unchanged")
	# remove_counter op path for player counters.
	var remove_events: Array = []
	var removed_lev := EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "remove_counter", "counter": "leverage", "amount": 2, "target": {"scope": "self"}},
		{},
		remove_events
	)
	assert_true(bool(removed_lev.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 4)
	assert_eq(_events_of_type(remove_events, "counter_removed").size(), 1)


func test_player_view_public_counters_and_debt_projection() -> void:
	var engine := _engine()
	_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["military"] = {"capacity": 1, "available": 0}
	var events: Array = []
	_add_counter_effect(engine, 0, "ward", 2, "any_opponent", {"seat": 1}, events)
	_add_counter_effect(engine, 0, "debt", 2, "any_opponent", {"seat": 1}, events)
	_add_counter_effect(engine, 0, "command", 1, "any_opponent", {"seat": 1}, events)
	_add_counter_effect(engine, 0, "leverage", 4, "any_opponent", {"seat": 1}, events)
	for viewer in [0, 1]:
		var view: Dictionary = engine.get_player_view(viewer)
		assert_false(view.has("seed"), "player views never expose seed")
		var opponent_entry: Dictionary = view["players"][1]
		assert_eq(int(opponent_entry.get("ward", -1)), 2, "Ward is public")
		assert_eq(int(opponent_entry.get("debt", -1)), 2, "Debt is public")
		assert_eq(int(opponent_entry.get("command", -1)), 1, "Command is public")
		assert_eq(int(opponent_entry.get("leverage", -1)), 4, "Leverage is public")
		var counters: Dictionary = opponent_entry.get("counters", {})
		assert_eq(int(counters.get("ward", -1)), 2)
		assert_eq(int(counters.get("command", -1)), 1)
		var projection: Dictionary = opponent_entry.get("debt_projection", {})
		assert_eq(int(projection.get("payment", -1)), 1, "projected payment uses primary capacity")
		assert_eq(int(projection.get("life_loss", -1)), 1, "projected unpaid life loss")
		assert_eq(int(projection.get("life_after", -1)), 23)
		assert_eq(int(projection.get("debt_after", -1)), 0, "projection reflects Debt clearing after S7")
	var own_view: Dictionary = engine.get_player_view(1)
	assert_eq(int((own_view["you"] as Dictionary).get("debt", -1)), 2)


func test_telemetry_canonical_hook_events_and_probes() -> void:
	var fake_engine := {
		"event_log":
		[
			{"type": "debt_added", "actor": 0, "payload": {"target_seat": 1, "amount": 2}},
			{"type": "debt_paid", "actor": 1, "payload": {"target_seat": 1, "amount": 1, "paid": 1}},
			{"type": "debt_unpaid", "actor": 1, "payload": {"target_seat": 1, "amount": 1, "unpaid": 1}},
			{"type": "life_lost", "actor": 1, "payload": {"seat": 1, "amount": 1, "cause": "debt"}},
			{"type": "ward_absorbed", "actor": 0, "payload": {"target_seat": 1, "amount": 2}},
			{"type": "ward_expired", "actor": 1, "payload": {"seat": 1, "amount": 1}},
			{
				"type": "resource_capacity_gained",
				"actor": 1,
				"payload": {"faction": "military", "amount": 1, "source_kind": "initiative"},
			},
		],
		"state": {"players": []},
	}
	var summary: Dictionary = BalanceMetricsScript.summarize(fake_engine)
	var counters: Dictionary = summary["counters"]
	assert_eq(int(counters.get("debt_added", 0)), 2)
	assert_eq(int(counters.get("debt_paid", 0)), 1)
	assert_eq(int(counters.get("debt_unpaid", 0)), 1)
	assert_eq(int(counters.get("ward_absorbed", 0)), 2)
	assert_eq(int(counters.get("ward_expired", 0)), 1)
	assert_eq(int(counters.get("life_lost", 0)), 1)
	var seat1: Dictionary = summary["counters_by_seat"]["1"]
	assert_eq(int(seat1.get("debt_added", 0)), 2)
	assert_eq(int(seat1.get("ward_absorbed", 0)), 2)
	assert_eq(int(seat1.get("ward_expired", 0)), 1)
	var seat_tel: Dictionary = summary["seat_telemetry"]["1"]
	assert_eq(int(seat_tel.get("second_player_bonus_spent", 0)), 1)
	assert_eq(int((seat_tel.get("life_lost_by_cause", {}) as Dictionary).get("debt", 0)), 1)
	var probe: Dictionary = ScenarioProbeHooksScript.run()
	assert_true(bool(probe.get("ok", false)), "hook probes pass: %s" % str(probe.get("errors", [])))
	var exercised: Array = probe.get("events_exercised", [])
	for event_id in [
		"debt_added",
		"debt_paid",
		"debt_unpaid",
		"ward_absorbed",
		"ward_expired",
		"life_lost",
		"status_added",
		"status_removed",
		"leverage_overflow"
	]:
		assert_true(exercised.has(event_id), "hook probe exercises %s" % event_id)


func test_reset_state_serialization_round_trip_and_clone() -> void:
	var engine := _engine([{}, {}], {"second_player_bonus_capacity_turns": 2})
	_start_match(engine)
	_finish_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	var events: Array = []
	_add_counter_effect(engine, 1, "ward", 2, "self", {}, events)
	_add_counter_effect(engine, 1, "debt", 1, "self", {}, events)
	_add_counter_effect(engine, 1, "command", 2, "self", {}, events)
	assert_true(not engine.state.format_rules.is_empty())
	assert_eq(int(engine.state.initiative_seat), 1)
	assert_eq(int(engine.state.initiative_turns_applied), 1)
	var before_hash := engine.state.state_hash()
	var cloned = engine.state.clone()
	assert_eq(cloned.state_hash(), before_hash)
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), before_hash)
	assert_eq(str(restored.state.rules_mode), "reset")
	assert_eq(int((restored.state.format_rules as Dictionary).get("second_player_bonus_capacity_turns", 0)), 2)
	assert_eq(DerivedState.get_player_counter(restored.state.get_player(1), "ward"), 2)
	assert_eq(DerivedState.get_player_counter(restored.state.get_player(1), "debt"), 1)
	# Legacy state omits reset-only fields from serialization.
	var legacy := _legacy_engine()
	_start_match(legacy)
	var legacy_dict: Dictionary = legacy.state.to_dict()
	assert_false(legacy_dict.has("rules_mode"), "legacy state omits rules_mode for golden parity")
	assert_false(legacy_dict.has("format_rules"))
	assert_false(legacy_dict.has("initiative_seat"))
	assert_false(legacy_dict.has("initiative_turns_applied"))
