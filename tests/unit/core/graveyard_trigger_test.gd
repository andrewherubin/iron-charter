extends "res://tests/framework/test_case.gd"
## Deterministic coverage for from-graveyard triggered abilities (source_zone: graveyard),
## card_entered_graveyard trigger events, once-per-turn triggers, and public/AI safety.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")
const GoldenReplayScript = preload("res://tests/unit/core/golden_replay_test.gd")

const GOLDEN_REPLAY_HASH := "14fb2c5a3e7f5dbb04d4a63af4c6a5c3021918d7066e2cf9e3c6b3df13074477"
const TEST_TOKEN_ID := "test_worker_token"


func _filler_deck(faction: String, count: int = 12) -> Array:
	var cards: Array = []
	for i in range(count):
		(
			cards
			. append(
				{
					"card_id": "filler_%s_%d" % [faction, i],
					"name": "Filler %d" % i,
					"kind": "unit",
					"factions": [faction],
					"cost": {"generic": 0, "pips": {}},
					"power": 1,
					"toughness": 1,
					"abilities": [],
				}
			)
		)
	return cards


func _token_defs() -> Dictionary:
	return (
		ContentRuntimeScript
		. token_defs_to_runtime(
			[
				{
					"id": TEST_TOKEN_ID,
					"name": "Test Worker",
					"factions": ["industry"],
					"power": 1,
					"toughness": 1,
					"abilities": [],
				},
			]
		)
	)


func _base_engine(seed_value: int = 5) -> GameEngine:
	var config := {
		"match_id": "graveyard_trigger",
		"seed": seed_value,
		"first_player_seat": 0,
		"token_defs": _token_defs(),
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": _filler_deck("industry")},
			{"name": "P2", "primary_faction": "military", "deck_config": _filler_deck("military")},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_eq(engine.state.phase, GameStateScript.Phase.SETUP, "match config should be accepted")
	return engine


func _action(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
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


func _require_ok(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	var result := _action(engine, actor, action_type, payload)
	assert_true(result.get("ok", false), "%s should succeed: %s" % [action_type, str(result)])
	return result


func _start(engine) -> void:
	_require_ok(engine, 0, "start_match", {})


func _advance_to_phase(engine, actor: int, target_phase: int) -> void:
	var guard := 0
	while engine.state.phase < target_phase and guard < 8:
		_require_ok(engine, actor, "end_phase", {})
		guard += 1
	assert_eq(engine.state.phase, target_phase, "seat %d should reach target phase %d" % [actor, target_phase])
	assert_eq(int(engine.state.active_seat), actor, "turn should still belong to seat %d" % actor)


func _end_turn(engine) -> void:
	var actor := int(engine.state.active_seat)
	var guard := 0
	while not engine.state.game_over and int(engine.state.active_seat) == actor and guard < 12:
		_require_ok(engine, actor, "end_phase", {})
		guard += 1
	assert_true(guard < 12, "turn should end within phase limit")
	assert_true(
		engine.state.game_over or int(engine.state.active_seat) != actor, "active seat should advance after ending turn"
	)


func _grave_trigger(trigger: String, effects: Array, options: Dictionary = {}) -> Dictionary:
	return {
		"kind": "triggered",
		"name": "Grave Trigger",
		"trigger": trigger,
		"condition": options.get("condition", null),
		"source_zone": "graveyard",
		"effects": effects,
		"once_per_turn": bool(options.get("once_per_turn", false)),
	}


func _battlefield_trigger(trigger: String, effects: Array) -> Dictionary:
	return {"kind": "triggered", "name": "Field Trigger", "trigger": trigger, "effects": effects}


func _spawn_card(
	engine,
	seat: int,
	zone: String,
	card_id: String,
	abilities: Array = [],
	kind: String = "unit",
	extra: Dictionary = {}
) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": kind,
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
		"abilities": abilities,
	}
	for key in extra.keys():
		config[key] = extra[key]
	var instance_id: int = engine._create_card_instance(seat, config, zone)
	engine._add_to_zone(engine.state.get_player(seat), zone, instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["face_up"] = zone != "hand" and zone != "deck" and zone != "operation_zone"
	card["ready"] = zone == "battlefield"
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return instance_id


func _destroy_unit(engine, seat: int, instance_id: int) -> Array:
	var events: Array = []
	var destroyed: bool = engine._destroy_nonleader(engine.state.get_player(seat), instance_id, events, "test")
	assert_true(destroyed, "unit should be destroyed")
	engine._run_checkpoint(events)
	return events


func _trigger(engine, trigger_name: String, seats: Array, context: Dictionary = {}) -> Array:
	var events: Array = []
	engine._trigger_event(trigger_name, seats, context, events)
	engine._resolve_pending_triggers(events)
	return events


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _resolved_source_ids(events: Array) -> Array:
	var ids: Array = []
	for raw in _events_of_type(events, "ability_trigger_resolved"):
		ids.append(int((raw as Dictionary).get("payload", {}).get("source_instance_id", -1)))
	return ids


func test_content_runtime_maps_source_zone_only_when_non_default() -> void:
	var base_ability := {
		"kind": "triggered",
		"name": "Grave Watcher",
		"trigger": "turn_started",
		"effects": [{"op": "gain_life", "amount": 1}],
	}
	var default_def := {
		"id": "test_default_zone",
		"name": "Default Zone",
		"type": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 1},
		"abilities": [base_ability],
	}
	var explicit_def := default_def.duplicate(true)
	explicit_def["id"] = "test_explicit_zone"
	explicit_def["abilities"][0]["source_zone"] = "battlefield"
	var graveyard_def := default_def.duplicate(true)
	graveyard_def["id"] = "test_graveyard_zone"
	graveyard_def["abilities"][0]["source_zone"] = "graveyard"
	var default_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(default_def)
	var explicit_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(explicit_def)
	var graveyard_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(graveyard_def)
	var default_ability: Dictionary = default_rt["abilities"][0]
	var explicit_ability: Dictionary = explicit_rt["abilities"][0]
	var graveyard_ability: Dictionary = graveyard_rt["abilities"][0]
	assert_false(default_ability.has("source_zone"), "absent source_zone must not add a runtime key")
	assert_false(explicit_ability.has("source_zone"), "explicit battlefield is canonicalized to absent")
	assert_eq(str(graveyard_ability.get("source_zone", "")), "graveyard")
	assert_eq(str(graveyard_ability.get("condition", "")), "")
	var keyword_defs := {
		"grave_kw":
		{
			"id": "grave_kw",
			"ability_template":
			{
				"kind": "triggered",
				"name": "Grave Keyword {amount}",
				"trigger": "turn_started",
				"source_zone": "graveyard",
				"effects": [{"op": "gain_life", "amount": "{amount}"}],
			},
		}
	}
	var keyword_card_def := default_def.duplicate(true)
	keyword_card_def["id"] = "test_keyword_grave"
	keyword_card_def["abilities"] = []
	keyword_card_def["keywords"] = [{"id": "grave_kw", "amount": 1}]
	var keyword_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(keyword_card_def, keyword_defs)
	var keyword_ability: Dictionary = keyword_rt["abilities"][0]
	assert_eq(str(keyword_ability.get("source_zone", "")), "graveyard", "keyword templates carry source_zone")


func test_golden_replay_hash_unchanged_without_source_zone() -> void:
	var golden_script = GoldenReplayScript.new()
	var engine = golden_script._run_script()
	assert_eq(
		engine.state.state_hash(),
		GOLDEN_REPLAY_HASH,
		"content without source_zone preserves the pinned golden replay state hash (2026-12-28 phase migration)"
	)


func test_graveyard_turn_started_triggers_only_from_graveyard_for_owning_player() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var gain_one := [_grave_trigger("turn_started", [{"op": "gain_life", "amount": 1}])]
	_spawn_card(engine, 0, "graveyard", "grave_p1", gain_one)
	_spawn_card(engine, 0, "hand", "hand_p1", gain_one)
	_spawn_card(engine, 0, "deck", "deck_p1", gain_one)
	_spawn_card(engine, 0, "battlefield", "bf_p1_grave_ability", gain_one)
	_spawn_card(engine, 0, "processing_zone", "proc_p1", gain_one)
	_spawn_card(engine, 0, "operation_zone", "op_p1", gain_one)
	_spawn_card(
		engine,
		0,
		"graveyard",
		"grave_battlefield_only",
		[_battlefield_trigger("turn_started", [{"op": "gain_life", "amount": 5}])]
	)
	_spawn_card(engine, 1, "graveyard", "grave_p2", gain_one)
	_trigger(engine, "turn_started", [0], {})
	assert_eq(int(p1["life"]), 31, "only the graveyard-source ability of the active player triggers")
	assert_eq(int(p2["life"]), 30, "opponent's graveyard source does not trigger on P1's turn")
	_trigger(engine, "turn_started", [1], {})
	assert_eq(int(p1["life"]), 31, "P1 graveyard source does not trigger on P2's turn")
	assert_eq(int(p2["life"]), 31, "P2 graveyard source triggers on P2's turn")


func test_graveyard_source_uses_graveyard_seat_and_owner_not_stale_controller() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var card_id := _spawn_card(
		engine, 0, "graveyard", "owned_grave", [_grave_trigger("turn_started", [{"op": "gain_life", "amount": 1}])]
	)
	engine.state.card_instances[str(card_id)]["controller_seat"] = 1
	_trigger(engine, "turn_started", [0], {})
	assert_eq(int(p1["life"]), 31, "graveyard ability triggers for the graveyard seat/owner")
	_trigger(engine, "turn_started", [1], {})
	assert_eq(int(p2["life"]), 30, "stale controller_seat does not grant the ability to another player")


func test_scenario_probe_exercises_graveyard_source_ability() -> void:
	var card_def := {
		"id": "probe_grave_watcher",
		"name": "Probe Grave Watcher",
		"type": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 1},
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Grave Watch",
				"trigger": "turn_started",
				"source_zone": "graveyard",
				"effects": [{"op": "gain_life", "amount": 1}],
			}
		],
	}
	var result: Dictionary = ScenarioProbeScript._probe_card(card_def, {"keywords_by_id": {}, "tokens": []})
	assert_true(
		result.get("ok", false), "probe should exercise graveyard-source card: %s" % str(result.get("error", ""))
	)
	var abilities: Array = result.get("abilities", [])
	assert_eq(abilities.size(), 1)
	var ability: Dictionary = abilities[0]
	assert_true(bool(ability.get("measured", false)), "graveyard-source ability should be measured")
	assert_eq(str(ability.get("source_zone", "")), "graveyard", "probe reports non-default source_zone")


func test_graveyard_unit_destroyed_self_trigger_and_another_card_condition() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var self_unit := _spawn_card(
		engine, 0, "battlefield", "self_unit", [_grave_trigger("unit_destroyed", [{"op": "draw_cards", "count": 1}])]
	)
	var hand_before: int = p1["zones"]["hand"].size()
	var deck_before: int = p1["zones"]["deck"].size()
	var events := _destroy_unit(engine, 0, self_unit)
	assert_true(p1["zones"]["graveyard"].has(self_unit), "destroyed unit enters graveyard before triggers queue")
	assert_eq(p1["zones"]["hand"].size(), hand_before + 1, "self-destruction triggers the unit's graveyard ability")
	assert_eq(p1["zones"]["deck"].size(), deck_before - 1, "triggered draw came from the deck")
	assert_eq(_events_of_type(events, "ability_trigger_resolved").size(), 1, "one self-trigger resolved")
	var engine2 := _base_engine()
	_start(engine2)
	var p1_guarded: Dictionary = engine2.state.get_player(0)
	var guarded := _spawn_card(
		engine2,
		0,
		"battlefield",
		"guarded_unit",
		[_grave_trigger("unit_destroyed", [{"op": "gain_life", "amount": 5}], {"condition": "another_card"})]
	)
	_destroy_unit(engine2, 0, guarded)
	assert_eq(int(p1_guarded["life"]), 30, "another_card rejects the source's own destruction")
	var other := _spawn_card(engine2, 0, "battlefield", "other_unit", [])
	_destroy_unit(engine2, 0, other)
	assert_eq(int(p1_guarded["life"]), 35, "another_card still triggers when a different unit is destroyed")


func test_graveyard_unit_destroyed_watcher_triggers_on_other_deaths() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var watcher := _spawn_card(
		engine, 0, "graveyard", "grave_watcher", [_grave_trigger("unit_destroyed", [{"op": "gain_life", "amount": 1}])]
	)
	var victim := _spawn_card(engine, 0, "battlefield", "victim", [])
	var events := _destroy_unit(engine, 0, victim)
	assert_eq(int(p1["life"]), 31, "graveyard watcher sees another friendly unit destroyed")
	assert_eq(_resolved_source_ids(events), [watcher])


func test_graveyard_attacked_trigger_requires_target_and_propagates_source_zone() -> void:
	var engine := _base_engine(9)
	_start(engine)
	var attacker := _spawn_card(engine, 0, "battlefield", "attacker", [])
	var grave_guard := _spawn_card(
		engine,
		1,
		"graveyard",
		"grave_guard",
		[
			_grave_trigger(
				"attacked",
				[
					{
						"op": "deal_damage_to_player",
						"amount": 2,
						"target": {"scope": "any_opponent", "min": 1, "max": 1},
					}
				]
			)
		]
	)
	_advance_to_phase(engine, 0, GameStateScript.Phase.COMBAT)
	var attack := _require_ok(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("type", "")), "ability_trigger", "targeted graveyard trigger opens a target prompt")
	assert_eq(int(pending.get("seat", -1)), 1, "defender controls the attacked trigger")
	assert_eq(int(pending.get("source_instance_id", -1)), grave_guard)
	assert_eq(str(pending.get("source_zone", "")), "graveyard", "pending trigger preserves graveyard source zone")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var resolve_actions: Array = []
	for raw in legal:
		if str((raw as Dictionary).get("type", "")) == "resolve_trigger":
			resolve_actions.append(raw)
	assert_eq(resolve_actions.size(), 1, "one legal target option for the graveyard attacked trigger")
	var wrong_actor := _action(engine, 0, "resolve_trigger", {"targets": [{"seat": 0}]})
	assert_false(wrong_actor.get("ok", true), "attacker cannot resolve defender's trigger")
	assert_true(attack.get("ok", false), "attack should succeed")
	var resolved := _require_ok(engine, 1, "resolve_trigger", {"targets": [{"seat": 0}]})
	assert_eq(int(engine.state.get_player(0)["life"]), 28, "resolved graveyard trigger dealt 2 damage")
	var resolved_events := _events_of_type(resolved.get("events", []), "ability_trigger_resolved")
	assert_eq(resolved_events.size(), 1)
	var payload: Dictionary = (resolved_events[0] as Dictionary).get("payload", {})
	assert_eq(str(payload.get("source_zone", "")), "graveyard", "resolved event marks graveyard source")
	assert_eq(
		str(engine.state.pending_decision.get("type", "")), "combat", "deferred blocks window opens after trigger"
	)


func test_graveyard_attackers_and_defender_triggers_resolve_in_apnap_order() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var attacker := _spawn_card(engine, 0, "battlefield", "attacker", [])
	_spawn_card(
		engine,
		0,
		"graveyard",
		"grave_attacker_watch",
		[_grave_trigger("attack_declared", [{"op": "gain_life", "amount": 1}])]
	)
	_spawn_card(
		engine, 1, "graveyard", "grave_defender_watch", [_grave_trigger("attacked", [{"op": "gain_life", "amount": 2}])]
	)
	_advance_to_phase(engine, 0, GameStateScript.Phase.COMBAT)
	var attack := _require_ok(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	assert_eq(int(p1["life"]), 31, "active player's graveyard attack trigger resolved")
	assert_eq(int(p2["life"]), 32, "defending player's graveyard attacked trigger resolved")
	var actors: Array = []
	for raw in _events_of_type(attack.get("events", []), "ability_trigger_resolved"):
		actors.append(int((raw as Dictionary).get("actor", -1)))
	assert_eq(actors, [0, 1], "active player's graveyard trigger resolves before defender's (APNAP)")


func test_graveyard_multiple_triggers_same_seat_use_trigger_order_choice() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var first := _spawn_card(
		engine, 0, "graveyard", "grave_first", [_grave_trigger("turn_started", [{"op": "gain_life", "amount": 1}])]
	)
	var second := _spawn_card(
		engine, 0, "graveyard", "grave_second", [_grave_trigger("turn_started", [{"op": "gain_life", "amount": 2}])]
	)
	var events := _trigger(engine, "turn_started", [0], {})
	assert_true(events.size() > 0, "trigger events emitted")
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("type", "")), "trigger_order", "two graveyard triggers require an order choice")
	assert_eq(int(pending.get("seat", -1)), 0)
	var triggers: Array = pending.get("triggers", [])
	assert_eq(triggers.size(), 2, "both graveyard triggers offered")
	var chosen_index := -1
	for raw_trigger in triggers:
		if int((raw_trigger as Dictionary).get("source_instance_id", -1)) == second:
			chosen_index = int((raw_trigger as Dictionary).get("index", -1))
	assert_true(chosen_index > 0, "second graveyard card should be the second candidate")
	var result := _require_ok(engine, 0, "order_triggers", {"trigger_index": chosen_index})
	assert_true(engine.state.pending_decision.is_empty(), "both triggers resolve after ordering")
	assert_eq(int(p1["life"]), 33, "both graveyard turn_started triggers resolved")
	assert_eq(
		_resolved_source_ids(result.get("events", [])), [second, first], "chosen graveyard trigger resolves first"
	)


func test_graveyard_trigger_once_per_turn_resets_next_turn() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var once := _spawn_card(
		engine,
		0,
		"graveyard",
		"grave_once",
		[_grave_trigger("unit_destroyed", [{"op": "gain_life", "amount": 1}], {"once_per_turn": true})]
	)
	var victim_one := _spawn_card(engine, 0, "battlefield", "victim_one", [])
	var victim_two := _spawn_card(engine, 0, "battlefield", "victim_two", [])
	_destroy_unit(engine, 0, victim_one)
	assert_eq(int(p1["life"]), 31, "first destruction this turn triggers once-per-turn ability")
	var used: Dictionary = engine.state.card_instances[str(once)].get("abilities_used", {})
	assert_eq(int(used.get("0", -1)), 1, "once-per-turn trigger records the turn number")
	_destroy_unit(engine, 0, victim_two)
	assert_eq(int(p1["life"]), 31, "second destruction in same turn does not retrigger")
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 0, "P1's next turn begins")
	var victim_three := _spawn_card(engine, 0, "battlefield", "victim_three", [])
	var events := _destroy_unit(engine, 0, victim_three)
	assert_eq(int(p1["life"]), 32, "once-per-turn graveyard trigger resets on a later turn")
	assert_eq(_resolved_source_ids(events), [once])


func test_graveyard_source_leaving_before_resolution_fizzles() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var source_a := _spawn_card(
		engine, 0, "graveyard", "source_a", [_grave_trigger("turn_started", [{"op": "recover_unit", "count": 1}])]
	)
	var source_b := _spawn_card(
		engine, 0, "graveyard", "source_b", [_grave_trigger("turn_started", [{"op": "gain_life", "amount": 10}])]
	)
	var events := _trigger(engine, "turn_started", [0], {})
	assert_eq(str(engine.state.pending_decision.get("type", "")), "trigger_order")
	var triggers: Array = engine.state.pending_decision.get("triggers", [])
	var index_a := -1
	for raw_trigger in triggers:
		if int((raw_trigger as Dictionary).get("source_instance_id", -1)) == source_a:
			index_a = int((raw_trigger as Dictionary).get("index", -1))
	assert_true(index_a >= 0, "source_a should be a candidate")
	var result := _require_ok(engine, 0, "order_triggers", {"trigger_index": index_a})
	assert_eq(int(p1["life"]), 30, "source_b fizzled after leaving the graveyard before resolution")
	assert_true(p1["zones"]["hand"].has(source_b), "source_b was recovered to hand")
	assert_true(p1["zones"]["graveyard"].has(source_a), "source_a remains in graveyard")
	var resolved_ids := _resolved_source_ids(result.get("events", []))
	assert_eq(resolved_ids, [source_a], "only source_a resolved; source_b fizzled silently")
	assert_true(events.size() > 0, "initial trigger event batch emitted")


func test_card_entered_graveyard_triggers_on_destroy_discard_directive_and_not_tokens() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var watcher := _spawn_card(
		engine,
		0,
		"graveyard",
		"grave_entry_watcher",
		[_grave_trigger("card_entered_graveyard", [{"op": "gain_life", "amount": 1}], {"condition": "another_card"})]
	)
	_advance_to_phase(engine, 0, GameStateScript.Phase.DEVELOPMENT)
	var victim := _spawn_card(engine, 0, "battlefield", "victim", [])
	var destroy_events := _destroy_unit(engine, 0, victim)
	assert_eq(int(p1["life"]), 31, "destroying a card into graveyard triggers another_card watcher")
	var entered := _events_of_type(destroy_events, "card_entered_graveyard")
	assert_eq(entered.size(), 1, "destroy emits one card_entered_graveyard event")
	var payload: Dictionary = (entered[0] as Dictionary).get("payload", {})
	assert_eq(int(payload.get("instance_id", -1)), victim)
	assert_eq(str(payload.get("from_zone", "")), "battlefield")
	assert_eq(str(payload.get("to_zone", "")), "graveyard")
	assert_eq(int(payload.get("graveyard_seat", -1)), 0)
	assert_eq(str(payload.get("context", {}).get("reason", "")), "test")
	var life_before_p2_entry: int = int(p1["life"])
	var p2_victim := _spawn_card(engine, 1, "battlefield", "p2_victim", [])
	var p2_events := _destroy_unit(engine, 1, p2_victim)
	assert_eq(int(p1["life"]), life_before_p2_entry, "opponent's graveyard entry does not trigger P1 watcher")
	var p2_entry := _events_of_type(p2_events, "card_entered_graveyard")
	assert_eq(p2_entry.size(), 1)
	assert_eq(int((p2_entry[0] as Dictionary).get("payload", {}).get("graveyard_seat", -1)), 1)
	var token_id := TokenHelperScript.create_token(engine, 0, TEST_TOKEN_ID)
	assert_true(token_id > 0, "token should be created")
	var token_events := _destroy_unit(engine, 0, token_id)
	assert_eq(_events_of_type(token_events, "card_entered_graveyard").size(), 0, "tokens never enter graveyard")
	assert_eq(int(p1["life"]), 31, "token destruction must not trigger graveyard-entry watcher")
	var hand_hand_before: int = p1["zones"]["hand"].size()
	var directive_id := _spawn_card(
		engine, 0, "hand", "test_directive", [], "directive", {"effects": [{"op": "gain_life", "amount": 0}]}
	)
	assert_eq(p1["zones"]["hand"].size(), hand_hand_before + 1)
	var play := _require_ok(engine, 0, "play_directive", {"instance_id": directive_id, "payment": {}})
	assert_true(p1["zones"]["graveyard"].has(directive_id), "directive enters graveyard after resolving")
	assert_eq(int(p1["life"]), 32, "directive entering graveyard triggers watcher")
	var directive_entries := _events_of_type(play.get("events", []), "card_entered_graveyard")
	assert_eq(directive_entries.size(), 1)
	assert_eq(str((directive_entries[0] as Dictionary).get("payload", {}).get("from_zone", "")), "hand")
	p1["zones"]["hand"] = []
	var discard_card := _spawn_card(engine, 0, "hand", "discard_me", [])
	var discard_events: Array = []
	var discard_effect := {"op": "discard_random", "target": {"scope": "any_player"}}
	var discard_result := EffectExecutor.apply_effect(engine, 1, discard_effect, {}, discard_events, {"seat": 0})
	assert_true(discard_result.get("ok", false), "discard_random should succeed")
	engine._resolve_pending_triggers(discard_events)
	assert_true(p1["zones"]["graveyard"].has(discard_card), "discarded card enters controller's graveyard")
	var discard_entries := _events_of_type(discard_events, "card_entered_graveyard")
	assert_eq(discard_entries.size(), 1)
	assert_eq(
		str((discard_entries[0] as Dictionary).get("payload", {}).get("context", {}).get("reason", "")),
		"discard_random"
	)
	assert_eq(int(p1["life"]), 33, "discard entry into graveyard triggers watcher")
	var watcher_events := _events_of_type(discard_events, "ability_trigger_resolved")
	assert_eq(watcher_events.size(), 1)
	assert_eq(int((watcher_events[0] as Dictionary).get("payload", {}).get("source_instance_id", -1)), watcher)


func test_card_entered_graveyard_self_entry_and_another_card_guard() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var self_unit := _spawn_card(
		engine,
		0,
		"battlefield",
		"entry_self",
		[_grave_trigger("card_entered_graveyard", [{"op": "gain_life", "amount": 5}])]
	)
	_destroy_unit(engine, 0, self_unit)
	assert_eq(int(p1["life"]), 35, "graveyard-entry ability triggers on its own entry by default")
	var engine2 := _base_engine()
	_start(engine2)
	var p1_guarded: Dictionary = engine2.state.get_player(0)
	var guarded := _spawn_card(
		engine2,
		0,
		"battlefield",
		"entry_guarded",
		[_grave_trigger("card_entered_graveyard", [{"op": "gain_life", "amount": 5}], {"condition": "another_card"})]
	)
	_destroy_unit(engine2, 0, guarded)
	assert_eq(int(p1_guarded["life"]), 30, "another_card prevents self-entry from triggering its own ability")


func test_operation_resolution_entering_graveyard_emits_graveyard_entry() -> void:
	var engine := _base_engine()
	_start(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var watcher := _spawn_card(
		engine,
		0,
		"graveyard",
		"op_entry_watcher",
		[_grave_trigger("card_entered_graveyard", [{"op": "gain_life", "amount": 1}], {"condition": "another_card"})]
	)
	var operation := _spawn_card(
		engine,
		0,
		"operation_zone",
		"test_operation",
		[],
		"operation",
		{"trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 1}]}
	)
	var events := _trigger(engine, "turn_started", [0], {})
	assert_true(p1["zones"]["graveyard"].has(operation), "resolved operation is placed in graveyard")
	assert_eq(int(p1["life"]), 32, "operation resolution and resulting graveyard entry both trigger life gain")
	var entries := _events_of_type(events, "card_entered_graveyard")
	assert_eq(entries.size(), 1, "resolved operation emits one graveyard entry event")
	var payload: Dictionary = (entries[0] as Dictionary).get("payload", {})
	assert_eq(int(payload.get("instance_id", -1)), operation)
	assert_eq(str(payload.get("from_zone", "")), "operation_zone")
	assert_eq(str(payload.get("context", {}).get("reason", "")), "operation_resolved")
	assert_eq(_resolved_source_ids(events), [watcher])


func test_graveyard_sources_are_public_and_heuristic_bot_handles_graveyard_triggers() -> void:
	var engine := _base_engine(11)
	_start(engine)
	var attacker := _spawn_card(engine, 0, "battlefield", "attacker", [])
	var grave_trigger := _spawn_card(
		engine,
		1,
		"graveyard",
		"grave_guard",
		[
			_grave_trigger(
				"attacked",
				[
					{
						"op": "deal_damage_to_player",
						"amount": 1,
						"target": {"scope": "any_opponent", "min": 1, "max": 1},
					}
				]
			)
		]
	)
	var viewer_one: Dictionary = engine.get_player_view(1)
	var players_one: Array = viewer_one.get("players", [])
	var grave_cards: Array = (players_one[1] as Dictionary).get("zones", {}).get("graveyard", {}).get("cards", [])
	assert_eq(grave_cards.size(), 1, "own graveyard cards are visible")
	var grave_card: Dictionary = grave_cards[0]
	var grave_abilities: Array = grave_card.get("abilities", [])
	assert_eq(str((grave_abilities[0] as Dictionary).get("source_zone", "")), "graveyard")
	var viewer_zero: Dictionary = engine.get_player_view(0)
	var opponent_grave_cards: Array = (
		(viewer_zero.get("players", [])[1] as Dictionary).get("zones", {}).get("graveyard", {}).get("cards", [])
	)
	assert_eq(opponent_grave_cards.size(), 1, "opponent graveyards are public in PlayerView")
	assert_eq(
		int((opponent_grave_cards[0] as Dictionary).get("instance_id", -1)),
		grave_trigger,
		"graveyard trigger source is public"
	)
	_advance_to_phase(engine, 0, GameStateScript.Phase.COMBAT)
	_require_ok(engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]})
	assert_eq(str(engine.state.pending_decision.get("type", "")), "ability_trigger")
	var view_for_bot: Dictionary = engine.get_player_view(1)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view_for_bot, legal, 1)
	assert_eq(str(chosen.get("type", "")), "resolve_trigger", "bot chooses a legal graveyard trigger resolution")
	var resolved := _require_ok(engine, 1, "resolve_trigger", chosen.get("payload", {}))
	assert_true(resolved.get("ok", false))
	assert_eq(int(engine.state.get_player(0)["life"]), 29)
