extends "res://tests/framework/test_case.gd"
## RESET-13: canonical event contract, emitters, aliases, probes, batch rules,
## snapshot destruction semantics, and once-per-change behavior.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const ScenarioProbeVocabScript = preload("res://src/sim/scenario_probe_vocab.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")

const CONTRACT_KEYS: Array[String] = [
	"event_id",
	"type",
	"actor_seat",
	"subject",
	"source",
	"controller",
	"amount",
	"context",
	"turn",
	"phase",
]


func _unit_def(
	card_id: String, faction: String = "industry", power: int = 2, toughness: int = 2, abilities: Array = []
) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": abilities,
	}


func _deck(card: Dictionary, count: int = 8) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append(card.duplicate(true))
	return out


func _token_defs() -> Dictionary:
	return {
		"citizen_token":
		(
			ContentRuntimeScript
			. token_def_to_runtime(
				{
					"id": "citizen_token",
					"name": "Citizen",
					"factions": [],
					"power": 1,
					"toughness": 1,
					"abilities": [],
				}
			)
		),
	}


func _engine(token_defs: Dictionary = {}) -> GameEngine:
	var config := {
		"match_id": "reset13",
		"seed": 4242,
		"first_player_seat": 0,
		"token_defs": token_defs,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": _deck(_unit_def("p1_filler", "industry", 1, 1)),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": _deck(_unit_def("p2_filler", "military", 1, 1)),
			},
		],
	}
	return GameEngineScript.create_match(config)


func _action(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	return engine.submit_action(
		{"action_id": engine.state.next_action_id, "actor": actor, "type": action_type, "payload": payload}
	)


func _start_to_development(engine) -> void:
	assert_true(_action(engine, 0, "start_match").get("ok", false))
	assert_true(_action(engine, 0, "end_phase").get("ok", false))
	assert_true(_action(engine, 0, "end_phase").get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)


func _spawn_battlefield(engine, seat: int, config: Dictionary, ready: bool = true, sick: bool = false) -> int:
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = sick
	card["damage"] = 0
	return iid


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _first(events: Array, event_type: String) -> Dictionary:
	var matches := _events_of_type(events, event_type)
	return matches[0] if not matches.is_empty() else {}


func _payload(event: Dictionary) -> Dictionary:
	var raw = event.get("payload", {})
	return raw if raw is Dictionary else {}


func _assert_contract_payload(event: Dictionary, expected_type: String) -> void:
	assert_eq(str(event.get("type", "")), expected_type, "event wrapper type")
	var payload := _payload(event)
	for key in CONTRACT_KEYS:
		assert_true(payload.has(key), "%s payload missing contract key %s" % [expected_type, key])
	assert_eq(str(payload.get("type", "")), expected_type, "payload type is canonical")
	assert_eq(int(payload.get("event_id", -1)), int(event.get("seq", -2)), "event_id matches seq")
	assert_true(payload.get("context", null) is Dictionary, "context is a dictionary")
	assert_true(payload.get("phase", null) is String, "phase is a phase name")


func _assert_no_alias_emitted(events: Array, allowed_quarantined: Array = []) -> void:
	for raw in events:
		if not (raw is Dictionary):
			continue
		var event_type := str((raw as Dictionary).get("type", ""))
		assert_false(EventContext.is_alias(event_type), "alias must not be emitted: %s" % event_type)
		if allowed_quarantined.is_empty():
			assert_false(event_type == "debt_collected" or event_type == "shield_absorbed")
		assert_false(EventContext.is_reserved_edict_event(event_type), "edict event emitted at launch")


func test_alias_map_resolves_to_canonical_without_duplicate_emission() -> void:
	assert_eq(EventContext.canonical_event_name("this_attacks"), "unit_attacks")
	assert_eq(EventContext.canonical_event_name("this_blocks"), "unit_blocks")
	assert_eq(EventContext.canonical_event_name("blocks"), "unit_blocks")
	assert_eq(EventContext.canonical_event_name("card_processed"), "unit_processed")
	assert_eq(EventContext.canonical_event_name("card_left_processing"), "processing_left")
	assert_eq(EventContext.canonical_event_name("enters_battlefield"), "permanent_entered_battlefield")
	assert_eq(EventContext.canonical_event_name("ETB"), "permanent_entered_battlefield")
	assert_eq(EventContext.canonical_event_name("tokens_created"), "token_created")
	assert_eq(EventContext.canonical_event_name("this_deals_combat_damage"), "damage_dealt")
	assert_eq(EventContext.canonical_event_name("shield_absorbed"), "ward_absorbed")
	assert_eq(EventContext.canonical_event_name("debt_collected"), "debt_paid")
	assert_eq(EventContext.canonical_event_name("debt_defaulted"), "debt_unpaid")
	assert_eq(EventContext.canonical_event_name("unit_exerted"), "unit_committed")
	assert_eq(EventContext.canonical_event_name("counter_changed"), "counter_added")
	assert_eq(EventContext.canonical_event_name("gain_command"), "counter_added")
	assert_eq(EventContext.canonical_event_name("leverage_spent"), "counter_removed")
	assert_eq(EventContext.canonical_event_name("opponent_turn_started"), "turn_started")
	assert_eq(EventContext.canonical_event_name("pin_unit"), "status_added")
	assert_eq(EventContext.canonical_event_name("dies", "leader"), "leader_destroyed")
	assert_eq(EventContext.canonical_event_name("dies", "unit"), "unit_destroyed")
	assert_eq(EventContext.canonical_event_name("scrap", "leader"), "leader_sacrificed")
	assert_eq(EventContext.canonical_event_name("combat_damage_to_player"), "damage_dealt")
	assert_eq(EventContext.canonical_event_name("card_discarded_random"), "card_discarded")
	assert_true(EventContext.is_reserved_edict_event("edict_repealed"))
	assert_eq(EventContext.canonical_event_name("edict_repealed"), "edict_removed")
	# Emitting through an alias produces exactly one canonical event.
	var engine := _engine()
	var events: Array = []
	var emitted := (
		EventContext
		. emit(
			engine,
			events,
			"card_processed",
			{
				"actor_seat": 0,
				"subject": 7,
				"subject_kind": "card",
				"controller": 0,
				"amount": 1,
				"context": {"faction": "industry"},
				"legacy": {"card_id": "test"},
				"trigger_seats": [],
			}
		)
	)
	assert_eq(str(emitted.get("type", "")), "unit_processed")
	assert_eq(events.size(), 1, "alias emission is canonicalized, not duplicated")
	assert_eq(str((events[0] as Dictionary).get("type", "")), "unit_processed")
	assert_true(_events_of_type(events, "card_processed").is_empty(), "no legacy alias event")
	_assert_contract_payload(events[0], "unit_processed")


func test_every_launch_event_has_contract_probe_and_generic_emitter_path() -> void:
	var engine := _engine()
	var events: Array = []
	for event_id in EventContext.LAUNCH_EVENTS:
		assert_true(str(event_id) != "", "launch event id")
		assert_true(EventContext.is_launch_event(str(event_id)))
		assert_true(ScenarioProbeVocabScript.has_event_probe(str(event_id)), "probe id for %s" % event_id)
		assert_eq(
			EventContext.event_probe_id(str(event_id)),
			"scenario_probe:event:%s" % event_id,
			"probe naming for %s" % event_id
		)
		var before := events.size()
		var event := (
			EventContext
			. emit(
				engine,
				events,
				str(event_id),
				{
					"actor_seat": 0,
					"subject": null,
					"subject_kind": "none",
					"source": null,
					"controller": null,
					"amount": 1,
					"context": {"probe": true},
					"trigger_seats": [],
				}
			)
		)
		assert_eq(events.size(), before + 1, "one event emitted for %s" % event_id)
		assert_eq(str(event.get("type", "")), str(event_id), "canonical type emit for %s" % event_id)
		_assert_contract_payload(event, str(event_id))
	var summary: Dictionary = ScenarioProbeVocabScript.event_probe_summary()
	assert_eq(
		(summary.get("events", []) as Array).size(),
		EventContext.LAUNCH_EVENTS.size(),
		"probe covers every launch event exactly once"
	)
	for raw_probe in summary.get("probes", []):
		assert_true(str(raw_probe).begins_with("scenario_probe:event:"), "probe surface id")
	# Every triggerable launch event has a non-empty scenario-probe trigger context.
	var trigger_source := _spawn_battlefield(engine, 0, _unit_def("probe_source", "industry", 1, 1))
	_spawn_battlefield(engine, 0, _unit_def("probe_other", "industry", 1, 1))
	var probe_list: Array = [
		"turn_started",
		"turn_ended",
		"phase_started",
		"phase_ended",
		"unit_deployed",
		"infrastructure_deployed",
		"leader_deployed",
		"permanent_entered_battlefield",
		"token_created",
		"card_played",
		"ability_activated",
		"card_drawn",
		"card_discarded",
		"card_entered_graveyard",
		"card_exiled",
		"unit_processed",
		"processing_left",
		"attack_declared",
		"unit_attacks",
		"attacked",
		"unit_blocks",
		"unit_blocked",
		"damage_dealt",
		"life_lost",
		"life_gained",
		"ward_absorbed",
		"ward_expired",
		"counter_added",
		"counter_removed",
		"counter_moved",
		"status_added",
		"status_removed",
		"unit_committed",
		"unit_ready",
		"resource_capacity_gained",
		"resource_spent",
		"debt_added",
		"debt_paid",
		"debt_unpaid",
		"unit_destroyed",
		"permanent_destroyed",
		"leader_destroyed",
		"unit_sacrificed",
		"permanent_sacrificed",
		"leader_sacrificed",
		"operation_triggered",
		"operation_resolved",
	]
	for event_id in probe_list:
		var ctx: Dictionary = ScenarioProbeScript._trigger_probe_context(engine, str(event_id), trigger_source)
		assert_false(ctx.is_empty(), "probe context for %s" % event_id)


func test_deploy_processing_and_token_events_are_canonical_batches() -> void:
	var engine := _engine(_token_defs())
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var card_id := int(p1["zones"]["hand"][0])
	var deploy := _action(engine, 0, "deploy_unit", {"instance_id": card_id, "payment": {}})
	assert_true(deploy.get("ok", false))
	var deploy_events: Array = deploy.get("events", [])
	var etb := _events_of_type(deploy_events, "permanent_entered_battlefield")
	assert_eq(etb.size(), 1, "deploy emits one battlefield entry")
	assert_eq(str(_payload(etb[0]).get("context", {}).get("reason", "")), "deploy_from_hand")
	var deployed := _first(deploy_events, "unit_deployed")
	_assert_contract_payload(deployed, "unit_deployed")
	assert_eq(int(_payload(deployed).get("subject", -1)), card_id)
	assert_eq(int(_payload(deployed).get("source", -1)), card_id)
	assert_eq(_events_of_type(deploy_events, "card_played").size(), 1)
	_assert_no_alias_emitted(deploy_events)
	# Process card: unit_processed + capacity event; no card_processed alias.
	var process_events: Array = []
	var hand_id := int(p1["zones"]["hand"][0])
	var before_capacity := int(p1["resources"]["industry"]["capacity"])
	var process := _action(engine, 0, "process_card", {"instance_id": hand_id, "resource_faction": "industry"})
	assert_true(process.get("ok", false))
	process_events = process.get("events", [])
	var processed := _first(process_events, "unit_processed")
	_assert_contract_payload(processed, "unit_processed")
	assert_eq(str(_payload(processed).get("context", {}).get("faction", "")), "industry")
	assert_true(_events_of_type(process_events, "card_processed").is_empty())
	var capacity_events := _events_of_type(process_events, "resource_capacity_gained")
	assert_eq(capacity_events.size(), 1)
	assert_eq(str(_payload(capacity_events[0]).get("context", {}).get("source_kind", "")), "process")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), before_capacity + 1)
	assert_eq(_events_of_type(process_events, "resource_spent").size(), 0)
	# Reclaim from processing: processing_left event with destination and no alias.
	var reclaim_events: Array = []
	var move := ZoneMover.move_card(
		engine, hand_id, "hand", {"events": reclaim_events, "actor_seat": 0, "reason": "reclaim", "to_seat": 0}
	)
	assert_true(move.get("ok", false))
	var left := _first(reclaim_events, "processing_left")
	_assert_contract_payload(left, "processing_left")
	assert_eq(str(_payload(left).get("context", {}).get("destination", "")), "hand")
	assert_true(_events_of_type(reclaim_events, "card_left_processing").is_empty())
	_assert_no_alias_emitted(reclaim_events)
	# Token batch: one token_created (count 3) + three ETB events, no unit_deployed.
	var token_events: Array = []
	var effect_result := EffectExecutor.apply_effect(
		engine, 0, {"op": "create_token", "token": "citizen_token", "count": 3}, {}, token_events
	)
	assert_true(effect_result.get("ok", false))
	var token_created := _events_of_type(token_events, "token_created")
	assert_eq(token_created.size(), 1, "batch token creation is one token_created event")
	assert_eq(int(_payload(token_created[0]).get("amount", 0)), 3)
	assert_eq(str(_payload(token_created[0]).get("context", {}).get("token_profile", "")), "citizen_token")
	var token_etb := _events_of_type(token_events, "permanent_entered_battlefield")
	assert_eq(token_etb.size(), 3, "permanent_entered_battlefield once per token")
	for raw_etb in token_etb:
		assert_eq(str(_payload(raw_etb).get("context", {}).get("reason", "")), "token")
	assert_true(_events_of_type(token_events, "unit_deployed").is_empty(), "tokens never emit unit_deployed")
	assert_true(_events_of_type(token_events, "tokens_created").is_empty(), "no legacy alias")
	_assert_no_alias_emitted(token_events)


func test_turn_phase_life_resource_and_combat_events_are_canonical() -> void:
	var engine := _engine()
	var start := _action(engine, 0, "start_match")
	assert_true(start.get("ok", false))
	var start_events: Array = start.get("events", [])
	var started := _first(start_events, "turn_started")
	_assert_contract_payload(started, "turn_started")
	assert_eq(str(_payload(started).get("phase", "")), "start")
	assert_true(_events_of_type(start_events, "phase_started").size() >= 1)
	# Advance to combat with a ready attacker and defender.
	assert_true(_action(engine, 0, "end_phase").get("ok", false))
	assert_true(_action(engine, 0, "end_phase").get("ok", false))
	var attacker := _spawn_battlefield(engine, 0, _unit_def("attacker", "industry", 3, 3))
	var blocker := _spawn_battlefield(engine, 1, _unit_def("blocker", "military", 1, 2))
	assert_true(_action(engine, 0, "end_phase").get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)
	var attack := _action(engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]})
	assert_true(attack.get("ok", false))
	var attack_events: Array = attack.get("events", [])
	var attack_declared := _first(attack_events, "attack_declared")
	_assert_contract_payload(attack_declared, "attack_declared")
	assert_eq(_events_of_type(attack_events, "attack_declared").size(), 1)
	var unit_attacks := _first(attack_events, "unit_attacks")
	_assert_contract_payload(unit_attacks, "unit_attacks")
	assert_eq(int(_payload(unit_attacks).get("subject", -1)), attacker)
	assert_eq(int(_payload(unit_attacks).get("context", {}).get("defending_player", -1)), 1)
	assert_eq(_events_of_type(attack_events, "attacked").size(), 1)
	var committed := _first(attack_events, "unit_committed")
	_assert_contract_payload(committed, "unit_committed")
	assert_eq(str(_payload(committed).get("context", {}).get("reason", "")), "attack")
	assert_true(_events_of_type(attack_events, "unit_exerted").is_empty())
	_assert_no_alias_emitted(attack_events)
	var block := _action(
		engine,
		1,
		"assign_blockers",
		{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": attacker}]}
	)
	assert_true(block.get("ok", false))
	var block_events: Array = block.get("events", [])
	var blocks := _events_of_type(block_events, "unit_blocks")
	assert_eq(blocks.size(), 1, "one unit_blocks per blocker")
	_assert_contract_payload(blocks[0], "unit_blocks")
	assert_eq(int(_payload(blocks[0]).get("subject", -1)), blocker)
	assert_eq(int(_payload(blocks[0]).get("context", {}).get("attacker", -1)), attacker)
	var blocked := _events_of_type(block_events, "unit_blocked")
	assert_eq(blocked.size(), 1, "one unit_blocked per blocked attacker")
	_assert_contract_payload(blocked[0], "unit_blocked")
	assert_true(_events_of_type(block_events, "unit_committed").size() >= 1)
	_assert_no_alias_emitted(block_events)
	var resolve_events: Array = []
	var resolve := _action(engine, 0, "resolve_combat")
	assert_true(resolve.get("ok", false))
	resolve_events = resolve.get("events", [])
	var card_damage: Array = []
	for raw_event in _events_of_type(resolve_events, "damage_dealt"):
		var ctx: Dictionary = _payload(raw_event).get("context", {})
		assert_eq(str(ctx.get("kind", "")), "combat")
		if str(ctx.get("target_kind", "")) == "card":
			card_damage.append(raw_event)
	assert_true(card_damage.size() >= 2, "blocker and attacker combat damage both emit damage_dealt")
	assert_true(_events_of_type(resolve_events, "combat_damage_to_unit").is_empty())
	assert_true(_events_of_type(resolve_events, "combat_damage_to_player").is_empty())
	_assert_no_alias_emitted(resolve_events)


func test_life_resource_and_discard_events_are_canonical() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var events: Array = []
	var gain := EffectExecutor.apply_effect(engine, 0, {"op": "gain_life", "amount": 2}, {}, events)
	assert_true(gain.get("ok", false))
	_assert_contract_payload(_first(events, "life_gained"), "life_gained")
	assert_eq(int(_first(events, "life_gained").get("payload", {}).get("amount", 0)), 2)
	events.clear()
	var loss := EffectExecutor.apply_effect(engine, 0, {"op": "lose_life", "amount": 3, "cause": "effect"}, {}, events)
	assert_true(loss.get("ok", false))
	var lost := _first(events, "life_lost")
	_assert_contract_payload(lost, "life_lost")
	assert_eq(str(_payload(lost).get("context", {}).get("cause", "")), "effect")
	assert_eq(int(_payload(lost).get("subject", -1)), 0)
	events.clear()
	var cap_before := int(engine.state.get_player(0)["resources"]["industry"]["capacity"])
	assert_true(
		(
			EffectExecutor
			. apply_effect(engine, 0, {"op": "gain_resource_capacity", "faction": "industry", "amount": 1}, {}, events)
			. get("ok", false)
		)
	)
	var gained := _first(events, "resource_capacity_gained")
	_assert_contract_payload(gained, "resource_capacity_gained")
	assert_eq(str(_payload(gained).get("context", {}).get("resource", "")), "industry")
	assert_eq(int(engine.state.get_player(0)["resources"]["industry"]["capacity"]), cap_before + 1)
	events.clear()
	assert_true(
		(
			EffectExecutor
			. apply_effect(engine, 0, {"op": "spend_resource", "faction": "industry", "amount": 1}, {}, events)
			. get("ok", false)
		)
	)
	var spent := _first(events, "resource_spent")
	_assert_contract_payload(spent, "resource_spent")
	assert_eq(int(_payload(spent).get("amount", 0)), 1)
	# Discard emits card_discarded (not legacy card_discarded_random).
	events.clear()
	assert_true(
		(
			EffectExecutor
			. apply_effect(
				engine, 0, {"op": "discard_random", "target": {"scope": "any_opponent"}}, {}, events, {"seat": 1}
			)
			. get("ok", false)
		)
	)
	var discarded := _first(events, "card_discarded")
	_assert_contract_payload(discarded, "card_discarded")
	assert_eq(int(_payload(discarded).get("seat", -1)), 1)
	assert_true(_events_of_type(events, "card_discarded_random").is_empty())
	_assert_no_alias_emitted(events)


func test_counter_status_batch_and_once_per_change_rules() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var unit := _spawn_battlefield(engine, 0, _unit_def("state_unit", "industry", 2, 2))
	var other := _spawn_battlefield(engine, 0, _unit_def("other_unit", "industry", 1, 1))
	var card: Dictionary = engine.state.card_instances[str(unit)]
	var other_card: Dictionary = engine.state.card_instances[str(other)]
	var events: Array = []
	var added := DerivedState.add_card_counter(
		engine, card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 3, events, {"reason": "test"}
	)
	assert_eq(int(added.get("added", 0)), 3)
	assert_eq(_events_of_type(events, "counter_added").size(), 1, "counter batch is one event")
	var added_event := _first(events, "counter_added")
	_assert_contract_payload(added_event, "counter_added")
	assert_eq(int(_payload(added_event).get("amount", 0)), 3)
	assert_eq(int(_payload(added_event).get("subject", -1)), unit)
	assert_eq(str(_payload(added_event).get("context", {}).get("counter_id", "")), "+1/+1")
	# Move 2 counters: one counter_moved, never added/removed.
	events.clear()
	var moved := DerivedState._move_card_counter(
		engine, card, other_card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 2, events, {"reason": "refit"}
	)
	assert_eq(int(moved.get("removed", 0)), 2)
	assert_eq(DerivedState.get_card_counter(card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 1)
	assert_eq(DerivedState.get_card_counter(other_card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 2)
	assert_eq(_events_of_type(events, "counter_moved").size(), 1)
	var moved_event := _first(events, "counter_moved")
	_assert_contract_payload(moved_event, "counter_moved")
	assert_eq(int(_payload(moved_event).get("amount", 0)), 2)
	assert_true(_events_of_type(events, "counter_added").is_empty(), "move never emits added")
	assert_true(_events_of_type(events, "counter_removed").is_empty(), "move never emits removed")
	# Removing counters emits one counter_removed.
	events.clear()
	var removed := DerivedState.remove_card_counter(
		engine, other_card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 2, events, {"reason": "test"}
	)
	assert_eq(int(removed.get("removed", 0)), 2)
	assert_eq(_events_of_type(events, "counter_removed").size(), 1)
	var removed_event := _first(events, "counter_removed")
	_assert_contract_payload(removed_event, "counter_removed")
	# Pin twice: status_added once per change; remove emits status_removed once.
	events.clear()
	DerivedState._pin_card(engine, card, events, {"reason": "pin", "actor_seat": 0})
	DerivedState._pin_card(engine, card, events, {"reason": "pin", "actor_seat": 0})
	var status_added := _events_of_type(events, "status_added")
	assert_eq(status_added.size(), 1, "re-pinning emits no extra status_added")
	_assert_contract_payload(status_added[0], "status_added")
	assert_eq(str(_payload(status_added[0]).get("context", {}).get("status_id", "")), "pinned")
	events.clear()
	DerivedState._clear_pin(engine, card, events, {"reason": "pin_cleared"})
	assert_eq(_events_of_type(events, "status_removed").size(), 1)
	_assert_contract_payload(_first(events, "status_removed"), "status_removed")
	# Commit/ready: unit_committed once per transition; unit_ready only committed->ready.
	events.clear()
	var commit = ZoneMover.commit_card(engine, card, events, {"reason": "exert", "actor_seat": 0})
	assert_true(bool(commit.get("changed", false)))
	assert_eq(_events_of_type(events, "unit_committed").size(), 1)
	var committed_event := _first(events, "unit_committed")
	_assert_contract_payload(committed_event, "unit_committed")
	assert_eq(str(_payload(committed_event).get("context", {}).get("reason", "")), "exert")
	ZoneMover.commit_card(engine, card, events, {"reason": "exert", "actor_seat": 0})
	assert_eq(_events_of_type(events, "unit_committed").size(), 1, "already committed emits nothing")
	events.clear()
	ZoneMover.ready_card(engine, card, events, {"reason": "start_s5", "actor_seat": 0})
	assert_eq(_events_of_type(events, "unit_ready").size(), 1)
	_assert_contract_payload(_first(events, "unit_ready"), "unit_ready")
	events.clear()
	ZoneMover.ready_card(engine, card, events, {"reason": "start_s5", "actor_seat": 0})
	assert_true(_events_of_type(events, "unit_ready").is_empty(), "ready->ready emits no unit_ready")


func test_unit_destroyed_snapshot_semantics_fallback_simulation() -> void:
	var engine := _engine(_token_defs())
	_start_to_development(engine)
	var fallback_ability := {
		"kind": "triggered",
		"name": "Fallback 1",
		"trigger": "unit_destroyed",
		"effects": [{"op": "create_token", "token": "citizen_token", "count": 1}],
	}
	var unit := _spawn_battlefield(engine, 0, _unit_def("fallback_unit", "underworld", 2, 2))
	var card: Dictionary = engine.state.card_instances[str(unit)]
	# Grant the Fallback trigger so only the pre-leave snapshot can resolve it.
	var granted := DerivedState.grant_ability(
		engine, card, fallback_ability, {"duration": "permanent", "source_instance_id": -1}
	)
	assert_true(bool(granted.get("granted", false)))
	assert_eq((card.get("granted_abilities", []) as Array).size(), 1)
	var events: Array = []
	assert_true(engine._destroy_nonleader(engine.state.get_player(0), unit, events, "lethal"))
	var destroyed := _first(events, "unit_destroyed")
	_assert_contract_payload(destroyed, "unit_destroyed")
	assert_eq(int(_payload(destroyed).get("subject", -1)), unit)
	assert_eq(str(_payload(destroyed).get("context", {}).get("reason", "")), "lethal")
	var snapshot: Dictionary = _payload(destroyed).get("context", {}).get("snapshot", {})
	assert_eq(str(snapshot.get("card_id", "")), "fallback_unit")
	assert_eq((snapshot.get("abilities", []) as Array).size(), 1, "snapshot keeps abilities before leave")
	assert_eq(str(((snapshot.get("abilities", []) as Array)[0] as Dictionary).get("name", "")), "Fallback 1")
	assert_eq(_events_of_type(events, "card_entered_graveyard").size(), 1, "graveyard event fires once")
	assert_true(engine.state.get_player(0)["zones"]["graveyard"].has(unit))
	# Grant layer is cleared on leaving, so resolution relies on the snapshot.
	assert_false(card.has("granted_abilities"))
	engine._run_checkpoint(events)
	var token_created := _events_of_type(events, "token_created")
	assert_eq(token_created.size(), 1, "snapshot Fallback trigger resolved after leave")
	var p1: Dictionary = engine.state.get_player(0)
	var tokens: Array = []
	for raw_iid in p1["zones"]["battlefield"]:
		var c: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
		if bool(c.get("is_token", false)):
			tokens.append(int(raw_iid))
	assert_eq(tokens.size(), 1, "Fallback created one Citizen token")
	assert_eq(_events_of_type(events, "unit_deployed").size(), 0, "token entry never emits unit_deployed")
	_assert_no_alias_emitted(events)


func test_destroy_sacrifice_exile_operation_and_game_end_events() -> void:
	var engine := _engine(_token_defs())
	_start_to_development(engine)
	var unit := _spawn_battlefield(engine, 0, _unit_def("victim_unit", "industry", 1, 1))
	var infra := _spawn_battlefield(
		engine,
		0,
		{
			"card_id": "victim_infra",
			"name": "Victim Infra",
			"kind": "infrastructure",
			"factions": ["industry"],
			"abilities": [],
		}
	)
	var events: Array = []
	assert_true(Checkpoint.sacrifice_permanent(engine, engine.state.get_player(0), unit, events, "cost"))
	var sacrificed := _first(events, "unit_sacrificed")
	_assert_contract_payload(sacrificed, "unit_sacrificed")
	assert_true(_events_of_type(events, "unit_destroyed").is_empty(), "sacrifice is not destruction")
	assert_eq(_events_of_type(events, "card_entered_graveyard").size(), 1)
	_assert_no_alias_emitted(events)
	events.clear()
	assert_true(engine._destroy_nonleader(engine.state.get_player(0), infra, events, "destroy"))
	var permanent_destroyed := _first(events, "permanent_destroyed")
	_assert_contract_payload(permanent_destroyed, "permanent_destroyed")
	assert_true(_events_of_type(events, "unit_destroyed").is_empty())
	assert_eq(_events_of_type(events, "card_entered_graveyard").size(), 1)
	_assert_no_alias_emitted(events)
	# Exile: card_exiled only, never destroy/sacrifice.
	var exiled_unit := _spawn_battlefield(engine, 0, _unit_def("exile_me", "industry", 1, 1))
	events.clear()
	var exile := ExileHelper.exile_card(engine, 0, exiled_unit, events, "exile")
	assert_true(exile.get("ok", false))
	var exiled := _first(events, "card_exiled")
	_assert_contract_payload(exiled, "card_exiled")
	assert_true(_events_of_type(events, "unit_destroyed").is_empty())
	assert_true(_events_of_type(events, "unit_sacrificed").is_empty())
	_assert_no_alias_emitted(events)
	# Operation lifecycle: operation_triggered + operation_resolved + graveyard entry.
	var op := (
		engine
		. _create_card_instance(
			0,
			{
				"card_id": "probe_operation",
				"name": "Probe Operation",
				"kind": "operation",
				"factions": ["industry"],
				"trigger": "turn_started",
				"effects": [{"op": "gain_life", "amount": 1}],
			},
			"operation_zone"
		)
	)
	var p1: Dictionary = engine.state.get_player(0)
	p1["zones"]["operation_zone"].append(op)
	engine.state.card_instances[str(op)]["zone"] = "operation_zone"
	events.clear()
	engine._trigger_event("turn_started", [0], {}, events)
	var triggered := _events_of_type(events, "operation_triggered")
	var resolved := _events_of_type(events, "operation_resolved")
	assert_eq(triggered.size(), 1, "operation_triggered once")
	assert_eq(resolved.size(), 1, "operation_resolved once")
	_assert_contract_payload(triggered[0], "operation_triggered")
	_assert_contract_payload(resolved[0], "operation_resolved")
	_assert_no_alias_emitted(events)
	# Player elimination + game_ended lifecycle.
	engine.state.get_player(1)["life"] = 0
	events.clear()
	engine._eliminate_player(1, "life_zero", events)
	assert_eq(_events_of_type(events, "player_eliminated").size(), 1)
	_assert_contract_payload(_first(events, "player_eliminated"), "player_eliminated")
	engine._check_victory(events)
	var game_ended := _events_of_type(events, "game_ended")
	assert_eq(game_ended.size(), 1, "game_ended emitted once")
	_assert_contract_payload(game_ended[0], "game_ended")
	assert_eq(str(_payload(game_ended[0]).get("context", {}).get("winner_seat", -1)), "0")
	_assert_no_alias_emitted(events)


func test_card_revealed_and_deck_shuffled_emitters_and_probes() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var events: Array = []
	var revealed := EventContext.emit_card_revealed(engine, events, 0, [1, 2], "probe")
	_assert_contract_payload(revealed, "card_revealed")
	assert_eq(int(_payload(revealed).get("amount", 0)), 2)
	var shuffled := EventContext.emit_deck_shuffled(engine, events, 0, 0, "probe")
	_assert_contract_payload(shuffled, "deck_shuffled")
	assert_true(ScenarioProbeVocabScript.has_event_probe("card_revealed"))
	assert_true(ScenarioProbeVocabScript.has_event_probe("deck_shuffled"))
	_assert_no_alias_emitted(events)
