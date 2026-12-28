extends "res://tests/framework/test_case.gd"
## RESET-12: unified ZoneMover, derived state, generic counters/statuses,
## capability flags, Pin, bounded grants, deterministic clone/serialize.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


func _unit_def(card_id: String, faction: String = "industry", power: int = 2, toughness: int = 2) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


func _deck(card: Dictionary, count: int = 8) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append(card.duplicate(true))
	return out


func _two_player_engine(token_defs: Dictionary = {}) -> GameEngine:
	var config := {
		"match_id": "reset12",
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


func _start_to_development(engine) -> void:
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(
		(
			engine
			. submit_action({"action_id": engine.state.next_action_id, "actor": 0, "type": "end_phase", "payload": {}})
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action({"action_id": engine.state.next_action_id, "actor": 0, "type": "end_phase", "payload": {}})
			. get("ok", false)
		)
	)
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


func _put_leader_on_battlefield(engine, seat: int) -> int:
	var player: Dictionary = engine.state.get_player(seat)
	var leader_id := int(player["leader"]["instance_id"])
	(
		ZoneMover
		. move_card(
			engine,
			leader_id,
			"battlefield",
			{
				"to_seat": seat,
				"reason": "test_deploy",
				"events": [],
				"face_up": true,
				"ready": true,
				"committed": false,
				"summoning_sick": false,
			}
		)
	)
	return leader_id


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _first_event(events: Array, event_type: String) -> Dictionary:
	var matches := _events_of_type(events, event_type)
	if matches.is_empty():
		return {}
	return matches[0]


func test_token_leaves_battlefield_vanishes_with_cleanup_events() -> void:
	var token_defs := {
		"worker":
		(
			ContentRuntimeScript
			. token_defs_to_runtime(
				[
					{
						"id": "worker",
						"name": "Worker",
						"factions": ["industry"],
						"power": 1,
						"toughness": 1,
						"abilities": [],
					}
				]
			)
			. get("worker", {})
		),
	}
	var engine := _two_player_engine(token_defs)
	var token_id := TokenHelperScript.create_token(engine, 0, "worker")
	assert_true(token_id > 0, "token should be created")
	var card: Dictionary = engine.state.card_instances[str(token_id)]
	DerivedState.add_card_counter(engine, card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 2, [], {"reason": "test"})
	DerivedState._pin_card(engine, card, [], {"source_instance_id": -1})
	assert_eq(DerivedState.get_card_counter(card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 2)
	assert_true(DerivedState.has_status(card, DerivedState.STATUS_PINNED))
	var events: Array = []
	var result := ZoneMover.move_card(
		engine, token_id, "graveyard", {"events": events, "actor_seat": 0, "reason": "destroy", "source": "test"}
	)
	assert_true(result.get("ok", false), "token move should succeed")
	assert_true(bool(result.get("vanished", false)), "token leaving battlefield vanishes")
	assert_false(engine.state.card_instances.has(str(token_id)), "token instance is erased")
	assert_false(engine.state.get_player(0)["zones"]["battlefield"].has(token_id))
	assert_false(engine.state.get_player(0)["zones"]["graveyard"].has(token_id), "token never enters graveyard")
	assert_eq(str(result.get("payload", {}).get("reason", "")), "destroy")
	assert_eq(str(result.get("payload", {}).get("from_zone", "")), "battlefield")
	assert_true((result.get("removed_counters", {}) as Dictionary).has(DerivedState.COUNTER_PLUS_ONE_PLUS_ONE))
	assert_true((result.get("removed_statuses", []) as Array).has(DerivedState.STATUS_PINNED))
	assert_eq(_events_of_type(events, "counter_removed").size(), 1, "counter cleanup emits one event")
	assert_eq(_events_of_type(events, "status_removed").size(), 1, "status cleanup emits one event")
	assert_true(_events_of_type(events, "unit_destroyed").is_empty(), "raw move does not emit destruction")


func test_processing_enter_adds_and_leave_removes_one_capacity() -> void:
	var engine := _two_player_engine()
	var p1: Dictionary = engine.state.get_player(0)
	var hand_id := int(p1["zones"]["hand"][0])
	var card: Dictionary = engine.state.card_instances[str(hand_id)]
	var events: Array = []
	var enter := (
		ZoneMover
		. move_card(
			engine,
			hand_id,
			"processing_zone",
			{
				"events": events,
				"actor_seat": 0,
				"reason": "process",
				"processed_faction": "industry",
				"face_up": true,
			}
		)
	)
	assert_true(enter.get("ok", false))
	assert_eq(int(enter.get("capacity_gained", -1)), 1)
	assert_eq(int(enter.get("payload", {}).get("capacity_gained", -1)), 1)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 2)
	assert_eq(int(p1["resources"]["industry"]["available"]), 2)
	assert_eq(str(card.get("processed_faction", "")), "industry")
	assert_eq(str(card.get("zone", "")), "processing_zone")
	assert_true(p1["zones"]["processing_zone"].has(hand_id))
	assert_false(p1["zones"]["hand"].has(hand_id))
	var leave_events: Array = []
	var leave := ZoneMover.move_card(
		engine, hand_id, "hand", {"events": leave_events, "actor_seat": 0, "reason": "reclaim", "face_up": false}
	)
	assert_true(leave.get("ok", false))
	assert_eq(int(leave.get("capacity_lost", -1)), 1)
	assert_eq(int(leave.get("payload", {}).get("capacity_lost", -1)), 1)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_eq(str(card.get("processed_faction", "")), "", "processed faction clears")
	assert_true(_events_of_type(leave_events, "resource_capacity_lost").size() == 1)
	assert_true(p1["zones"]["hand"].has(hand_id))
	assert_false(p1["zones"]["processing_zone"].has(hand_id))
	var invalid := ZoneMover.move_card(engine, hand_id, "hand", {})
	assert_false(invalid.get("ok", true), "card must be held in a zone to move")


func test_leader_redeployment_tax_only_on_destroy_or_sacrifice() -> void:
	var engine := _two_player_engine()
	var p1: Dictionary = engine.state.get_player(0)
	var leader_id := int(p1["leader"]["instance_id"])
	assert_eq(int(p1["leader"]["tax_generic"]), 0)
	var events: Array = []
	_put_leader_on_battlefield(engine, 0)
	var leader: Dictionary = engine.state.card_instances[str(leader_id)]
	DerivedState.add_card_counter(engine, leader, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 1, events, {"reason": "test"})
	DerivedState._pin_card(engine, leader, events, {"source_instance_id": -1})
	engine._destroy_or_sacrifice_leader(0, leader_id, events, "destroyed")
	assert_eq(int(p1["leader"]["tax_generic"]), 2, "destroyed adds +2")
	assert_eq(DerivedState.get_card_counter(leader, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 0, "counters clear")
	assert_false(DerivedState.has_status(leader, DerivedState.STATUS_PINNED), "statuses clear")
	_put_leader_on_battlefield(engine, 0)
	engine._destroy_or_sacrifice_leader(0, leader_id, events, "sacrificed")
	assert_eq(int(p1["leader"]["tax_generic"]), 4, "sacrificed adds +2")
	_put_leader_on_battlefield(engine, 0)
	engine._destroy_or_sacrifice_leader(0, leader_id, events, "returned")
	assert_eq(int(p1["leader"]["tax_generic"]), 4, "returned leader does not add tax")
	assert_true(p1["zones"]["leader_zone"].has(leader_id))
	assert_false(p1["zones"]["battlefield"].has(leader_id))
	assert_eq(str(leader.get("zone", "")), "leader_zone")
	var left_events := _events_of_type(events, "leader_left_battlefield")
	assert_eq(left_events.size(), 3)
	assert_eq(str((left_events[2] as Dictionary).get("payload", {}).get("reason", "")), "returned")


func test_derived_stats_layers_and_counters_clear_on_zone_change() -> void:
	var engine := _two_player_engine()
	var unit_id := _spawn_battlefield(engine, 0, _unit_def("layered_unit", "industry", 2, 2), true, false)
	var card: Dictionary = engine.state.card_instances[str(unit_id)]
	assert_eq(int(card.get("base_power", 0)), 2)
	assert_eq(int(card.get("base_toughness", 0)), 2)
	var events: Array = []
	var added := DerivedState.add_card_counter(
		engine, card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 2, events, {"reason": "test"}
	)
	assert_true(added.get("ok", false))
	assert_eq(int(added.get("added", -1)), 2)
	assert_eq(int(added.get("overflow", -1)), 0)
	assert_eq(DerivedState.get_card_counter(card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 2)
	StatEffects.recompute(engine)
	assert_eq(int(card.get("power", 0)), 4, "base 2 + two +1/+1 counters")
	assert_eq(int(card.get("toughness", 0)), 4)
	assert_eq(int(card.get("base_power", 0)), 2, "base stats are never mutated by counters")
	assert_eq(int(card.get("base_toughness", 0)), 2)
	# Temporary modifier layer.
	var temp_effect := {
		"op": "modify_stats",
		"target": {"scope": "friendly_unit"},
		"power": 1,
		"toughness": -1,
		"duration": "until_end_of_turn"
	}
	var applied := EffectExecutor.apply_effect(
		engine, 0, temp_effect, card, events, {"instance_id": unit_id}, {"source_instance_id": unit_id}
	)
	assert_true(applied.get("ok", false), "temporary modifier applies")
	StatEffects.recompute(engine)
	assert_eq(int(card.get("power", 0)), 5, "base 2 + counters 2 + temporary 1")
	assert_eq(int(card.get("toughness", 0)), 3, "base 2 + counters 2 - temporary 1")
	assert_eq(_events_of_type(events, "counter_added").size(), 1)
	# Named status and counters are removed on zone change.
	DerivedState._pin_card(engine, card, events, {"source_instance_id": -1})
	var move_events: Array = []
	var moved := ZoneMover.move_card(
		engine, unit_id, "hand", {"events": move_events, "actor_seat": 0, "reason": "bounce", "face_up": false}
	)
	assert_true(moved.get("ok", false))
	assert_eq(str(card.get("zone", "")), "hand")
	assert_eq(
		DerivedState.get_card_counter(card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 0, "counters clear on zone change"
	)
	assert_true((card.get("counters", {}) as Dictionary).is_empty())
	assert_false(DerivedState.has_status(card, DerivedState.STATUS_PINNED))
	assert_true(DerivedState.get_statuses(card).is_empty())
	assert_eq(int(card.get("power", 0)), 2, "effective stats revert to base after cleanup")
	assert_eq(int(card.get("toughness", 0)), 2)
	assert_eq(int(card.get("base_power", 0)), 2)
	assert_eq(_events_of_type(move_events, "counter_removed").size(), 1)
	assert_eq(_events_of_type(move_events, "status_removed").size(), 1)
	var removed_event := _first_event(move_events, "counter_removed")
	assert_eq(str(removed_event.get("payload", {}).get("reason", "")), "left_battlefield")
	assert_eq(engine.state.get_player(0)["zones"]["hand"].has(unit_id), true)


func test_pin_and_capability_flags_block_attack_and_block() -> void:
	var engine := _two_player_engine()
	var ready_unit := _spawn_battlefield(engine, 0, _unit_def("ready_unit", "industry", 2, 2), true, false)
	var card: Dictionary = engine.state.card_instances[str(ready_unit)]
	var base_caps := DerivedState.capabilities(card, 0)
	assert_true(bool(base_caps["can_attack"]) and bool(base_caps["can_block"]))
	assert_false(bool(base_caps["must_attack"]) or bool(base_caps["cannot_block"]))
	var events: Array = []
	var pinned := DerivedState._pin_card(engine, card, events, {"source_instance_id": -1})
	assert_true(bool(pinned.get("added", false)))
	assert_true(bool(card.get("pinned", false)), "legacy pinned alias remains")
	assert_true(bool((card.get("statuses", {}) as Dictionary).get("pinned", false)), "statuses map is canonical")
	assert_false(bool(DerivedState.capabilities(card, 0)["can_attack"]))
	assert_false(bool(DerivedState.capabilities(card, 0)["can_block"]))
	assert_false(LegalActionsScript._can_attack(card, 0))
	assert_false(LegalActionsScript._can_block(card, 0))
	var pin_event := _first_event(events, "status_added")
	assert_eq(int(pin_event.get("payload", {}).get("target_instance_id", -1)), ready_unit)
	assert_eq(str(pin_event.get("payload", {}).get("status_id", "")), "pinned")
	var repin := DerivedState._pin_card(engine, card, events, {"source_instance_id": -1})
	assert_true(bool(repin.get("already_present", false)), "pin does not stack")
	assert_eq(_events_of_type(events, "status_added").size(), 1, "re-pinning does not emit another add")
	var cleared := DerivedState._clear_pin(engine, card, events, {"reason": "test"})
	assert_true(bool(cleared.get("removed", false)))
	assert_false(card.has("pinned"))
	assert_true(DerivedState.capabilities(card, 0)["can_attack"])
	assert_eq(_events_of_type(events, "status_removed").size(), 1)
	# Capability flags on a flagged token.
	var flagged = _spawn_battlefield(
		engine,
		1,
		{
			"card_id": "flagged_token",
			"name": "Flagged",
			"kind": "unit",
			"factions": [],
			"power": 1,
			"toughness": 1,
			"abilities": [],
			"capability_flags": ["cannot_block", "must_attack"],
		},
		true,
		false,
	)
	var flagged_card: Dictionary = engine.state.card_instances[str(flagged)]
	var flagged_caps := DerivedState.capabilities(flagged_card, 1)
	assert_true(bool(flagged_caps["cannot_block"]))
	assert_true(bool(flagged_caps["must_attack"]))
	assert_true(bool(flagged_caps["can_attack"]))
	assert_false(bool(flagged_caps["can_block"]))
	assert_true(DerivedState._must_attack_now(flagged_card, 1))
	flagged_card["summoning_sick"] = true
	assert_false(DerivedState.can_attack(flagged_card, 1), "summoning sick cannot attack")
	assert_false(DerivedState._must_attack_now(flagged_card, 1), "cannot be forced to attack while sick")
	# Combat validation and legal actions respect cannot_block.
	var engine2 := _two_player_engine()
	_start_to_development(engine2)
	var attacker := _spawn_battlefield(engine2, 0, _unit_def("attacker", "industry", 2, 2), true, false)
	var flag_blocker := _spawn_battlefield(
		engine2,
		1,
		{
			"card_id": "flag_blocker",
			"name": "Flag Blocker",
			"kind": "unit",
			"factions": ["military"],
			"power": 1,
			"toughness": 1,
			"abilities": [],
			"capability_flags": ["cannot_block"],
		},
		true,
		false,
	)
	assert_true(
		(
			engine2
			. submit_action({"action_id": engine2.state.next_action_id, "actor": 0, "type": "end_phase", "payload": {}})
			. get("ok", false)
		)
	)
	assert_eq(engine2.state.phase, GameStateScript.Phase.COMBAT)
	assert_true(
		(
			engine2
			. submit_action(
				{
					"action_id": engine2.state.next_action_id,
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": attacker, "target_seat": 1}]},
				}
			)
			. get("ok", false)
		)
	)
	var legal: Array = LegalActionsScript.list_legal_actions(engine2)
	for raw_action in legal:
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "assign_blockers":
			var assignments = ((raw_action as Dictionary).get("payload", {}) as Dictionary).get("assignments", [])
			for raw_assignment in assignments:
				if raw_assignment is Dictionary:
					assert_ne(
						int((raw_assignment as Dictionary).get("blocker_instance_id", -1)),
						flag_blocker,
						"cannot_block token excluded from legal blockers"
					)
	var rejected := (
		engine2
		. submit_action(
			{
				"action_id": engine2.state.next_action_id,
				"actor": 1,
				"type": "assign_blockers",
				"payload": {"assignments": [{"blocker_instance_id": flag_blocker, "attacker_instance_id": attacker}]},
			}
		)
	)
	assert_false(rejected.get("ok", true), "cannot_block token cannot be assigned as blocker")
	assert_eq(str(rejected.get("error", "")), "INVALID_BLOCKER")
	# Pin clears in status map at controller's next Start S5.
	var start_events: Array = []
	DerivedState._pin_card(
		engine2, engine2.state.card_instances[str(attacker)], start_events, {"source_instance_id": -1}
	)
	TurnFlow.ready_battlefield_cards(engine2, engine2.state.get_player(0), start_events)
	assert_false(DerivedState.has_status(engine2.state.card_instances[str(attacker)], DerivedState.STATUS_PINNED))
	assert_eq(_events_of_type(start_events, "status_removed").size(), 1)


func test_player_counters_persist_caps_and_expiry_hooks() -> void:
	var engine := _two_player_engine()
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var events: Array = []
	var cmd := DerivedState.add_player_counter(engine, p1, "command", 7, events, {"reason": "gain"})
	assert_eq(int(cmd.get("after", -1)), 5, "Command cap 5")
	assert_eq(int(cmd.get("overflow", -1)), 2)
	assert_eq(DerivedState._counter_cap("command"), 5)
	assert_eq(DerivedState._counter_cap("leverage"), 6)
	assert_eq(DerivedState._counter_cap("debt"), 2)
	assert_eq(DerivedState._counter_expiry("debt"), "clears_at_start_s7")
	assert_eq(DerivedState._counter_expiry("ward"), "start_s6_of_warded_players_next_turn")
	assert_eq(DerivedState._counter_overflow_event("leverage"), "leverage_overflow")
	var lev := DerivedState.add_player_counter(engine, p1, "leverage", 8, events, {"reason": "gain"})
	assert_eq(int(lev.get("after", -1)), 6, "Leverage cap 6")
	assert_eq(int(lev.get("overflow", -1)), 2)
	var ward := DerivedState.add_player_counter(engine, p1, "ward", 3, events, {"reason": "gain"})
	assert_eq(int(ward.get("after", -1)), 3)
	var debt := DerivedState.add_player_counter(engine, p2, "debt", 5, events, {"reason": "gain"})
	assert_eq(int(debt.get("after", -1)), 2, "generic Debt cap 2")
	assert_eq(int(debt.get("overflow", -1)), 3)
	assert_eq(int(p2.get("debt", 0)), 2, "legacy scalar alias stays synchronized")
	assert_eq(int(p2.get("counters", {}).get("debt", 0)), 2)
	assert_eq(_events_of_type(events, "counter_added").size(), 4)
	# Caps absorb further gains without events.
	var capped := DerivedState.add_player_counter(engine, p1, "command", 2, events, {"reason": "gain"})
	assert_eq(int(capped.get("added", -1)), 0)
	assert_eq(int(capped.get("overflow", -1)), 2)
	assert_eq(_events_of_type(events, "counter_added").size(), 4)
	# Expiry hooks are generic and only touch matching expiry metadata.
	DerivedState.add_player_counter(engine, p2, "command", 1, events, {"reason": "gain"})
	var expire_events: Array = []
	var expired := DerivedState.expire_player_counters(
		engine, p1, "start_s6_of_warded_players_next_turn", expire_events, {"seat": 0}
	)
	assert_eq(int((expired.get("removed", {}) as Dictionary).get("ward", -1)), 3)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 0)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 5, "Command persists past expiry hook")
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 6, "Leverage persists past expiry hook")
	assert_eq(_events_of_type(expire_events, "counter_removed").size(), 1)
	var removed := DerivedState.remove_player_counter(engine, p1, "command", 2, events, {"reason": "spend"})
	assert_eq(int(removed.get("removed", -1)), 2)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 3)
	assert_eq(_events_of_type(events, "counter_removed").size(), 1)
	# Player counters persist across turns and unrelated card zone changes.
	var unit_id := _spawn_battlefield(engine, 0, _unit_def("persist_unit", "industry", 1, 1), true, false)
	ZoneMover.move_card(engine, unit_id, "hand", {"events": events, "actor_seat": 0, "reason": "bounce"})
	for _i in range(8):
		var actor := int(engine.state.active_seat)
		if engine.state.game_over:
			break
		engine.submit_action(
			{"action_id": engine.state.next_action_id, "actor": actor, "type": "end_phase", "payload": {}}
		)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 3, "Command persists across turns")
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 6, "Leverage persists across turns")
	assert_eq(DerivedState.get_player_counter(p2, "command"), 1, "opponent Command persists")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "legacy Debt still clears at Start until RESET-17A")
	assert_eq(int(p2.get("debt", -1)), 0)
	assert_eq(DerivedState.get_player_counters(p1).get("command", -1), 3)
	# Legacy scalar aliases stay readable and writable through the generic API.
	p1["shield"] = 2
	assert_eq(DerivedState.get_player_counter(p1, "shield"), 2)
	DerivedState.set_player_counter(p1, "shield", 1)
	assert_eq(int(p1["shield"]), 1)
	assert_eq(int((p1["counters"] as Dictionary).get("shield", -1)), 1)


func test_granted_abilities_bounded_single_layer() -> void:
	var engine := _two_player_engine()
	var unit_id := _spawn_battlefield(engine, 0, _unit_def("grant_target", "industry", 1, 1), true, false)
	var card: Dictionary = engine.state.card_instances[str(unit_id)]
	var base_count: int = (card.get("abilities", []) as Array).size()
	var trigger_ability := {"kind": "triggered", "trigger": "unit_deployed", "effects": []}
	for _i in range(DerivedState.MAX_GRANTED_ABILITIES):
		var granted := DerivedState.grant_ability(engine, card, trigger_ability, {"source_instance_id": -1})
		assert_true(bool(granted.get("granted", false)), "grant under cap succeeds")
	assert_eq(DerivedState.granted_abilities(engine, card).size(), DerivedState.MAX_GRANTED_ABILITIES)
	assert_eq(DerivedState._abilities_for(engine, card).size(), base_count + DerivedState.MAX_GRANTED_ABILITIES)
	var over := DerivedState.grant_ability(engine, card, trigger_ability, {"source_instance_id": -1})
	assert_false(bool(over.get("ok", true)), "grant beyond cap is rejected")
	assert_eq(str(over.get("error", "")), "GRANT_LIMIT")
	var invalid := DerivedState.grant_ability(
		engine, card, {"kind": "replacement", "effects": []}, {"source_instance_id": -1}
	)
	assert_eq(str(invalid.get("error", "")), "INVALID_ABILITY")
	var nested := DerivedState.grant_ability(
		engine,
		card,
		{"kind": "static", "effects": [{"op": "grant_keyword", "keyword": "x"}]},
		{"source_instance_id": -1}
	)
	assert_eq(str(nested.get("error", "")), "INVALID_ABILITY", "granted abilities cannot grant")
	# Bounded temporary grant cleans up at end of turn and on zone change.
	var engine2 := _two_player_engine()
	var other_id := _spawn_battlefield(engine2, 0, _unit_def("temp_grant_target", "industry", 1, 1), true, false)
	var other_card: Dictionary = engine2.state.card_instances[str(other_id)]
	var temp_grant := DerivedState.grant_ability(
		engine2,
		other_card,
		{"kind": "activated", "timing": "development", "effects": []},
		{"source_instance_id": -1, "duration": "until_end_of_turn"}
	)
	assert_true(bool(temp_grant.get("granted", false)))
	assert_eq(DerivedState.granted_abilities(engine2, other_card).size(), 1)
	TurnFlow.clear_end_of_turn_damage(engine2)
	assert_true(DerivedState.granted_abilities(engine2, other_card).is_empty(), "temporary grant expires")
	var permanent_grant := DerivedState.grant_ability(
		engine2, other_card, {"kind": "static", "effects": []}, {"source_instance_id": -1}
	)
	assert_true(bool(permanent_grant.get("granted", false)))
	ZoneMover.move_card(engine2, other_id, "graveyard", {"events": [], "actor_seat": 0, "reason": "destroy"})
	assert_true(DerivedState.granted_abilities(engine2, other_card).is_empty(), "zone change clears grants")


func test_determinism_clone_serialize_with_counters_statuses_and_grants() -> void:
	var defs := {
		"worker":
		(
			ContentRuntimeScript
			. token_defs_to_runtime(
				[
					{
						"id": "worker",
						"name": "Worker",
						"factions": ["industry"],
						"power": 1,
						"toughness": 1,
						"abilities": []
					}
				]
			)
			. get("worker", {})
		)
	}
	var engine := _two_player_engine(defs)
	_start_to_development(engine)
	var unit_id := _spawn_battlefield(engine, 0, _unit_def("state_unit", "industry", 2, 2), true, false)
	var card: Dictionary = engine.state.card_instances[str(unit_id)]
	var events: Array = []
	DerivedState.add_card_counter(engine, card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 2, events, {"reason": "seed"})
	DerivedState._pin_card(engine, card, events, {"source_instance_id": -1})
	DerivedState.grant_ability(
		engine, card, {"kind": "triggered", "trigger": "unit_deployed", "effects": []}, {"source_instance_id": -1}
	)
	var p1: Dictionary = engine.state.get_player(0)
	DerivedState.add_player_counter(engine, p1, "command", 2, events, {"reason": "seed"})
	DerivedState.add_player_counter(engine, p1, "leverage", 3, events, {"reason": "seed"})
	DerivedState.add_player_counter(engine, p1, "ward", 1, events, {"reason": "seed"})
	StatEffects.recompute(engine)
	var hash_before: String = engine.state.state_hash()
	var canonical_before: Dictionary = engine.state.to_canonical_dict()
	var cloned = engine.state.clone()
	assert_eq(cloned.state_hash(), hash_before, "clone hash matches")
	assert_eq(cloned.to_canonical_dict(), canonical_before, "clone canonical state matches")
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), hash_before, "deserialized hash matches")
	assert_eq(restored.state.to_canonical_dict(), canonical_before, "deserialized canonical state matches")
	assert_eq(restored.event_log, engine.event_log, "event log round trips")
	# Serialized non-empty maps survive, empty maps remain omitted for legacy parity.
	var serialized_players: Array = engine.state.to_dict()["players"]
	var player_dict: Dictionary = serialized_players[0]
	assert_true((player_dict.get("counters", {}) as Dictionary).has("command"))
	var serialized_cards: Dictionary = engine.state.to_dict()["card_instances"]
	var card_dict: Dictionary = serialized_cards[str(unit_id)]
	assert_true((card_dict.get("counters", {}) as Dictionary).has(DerivedState.COUNTER_PLUS_ONE_PLUS_ONE))
	assert_true((card_dict.get("statuses", {}) as Dictionary).has(DerivedState.STATUS_PINNED))
	# Same operations on original, clone, and restored produce identical hashes/events.
	var sim_clone = GameEngineScript.deserialize(engine.serialize())
	var events_a: Array = []
	var events_b: Array = []
	ZoneMover.move_card(engine, unit_id, "hand", {"events": events_a, "actor_seat": 0, "reason": "bounce"})
	ZoneMover.move_card(sim_clone, unit_id, "hand", {"events": events_b, "actor_seat": 0, "reason": "bounce"})
	assert_eq(engine.state.state_hash(), sim_clone.state.state_hash(), "replay hashes match after move")
	assert_eq(events_a, events_b, "deterministic event payloads")
	var token_a := TokenHelperScript.create_token(engine, 0, "worker")
	var token_b := TokenHelperScript.create_token(sim_clone, 0, "worker")
	assert_eq(token_a, token_b, "deterministic instance ids")
	assert_eq(engine.state.state_hash(), sim_clone.state.state_hash())


func test_zone_mover_rejects_invalid_moves_without_mutation() -> void:
	var engine := _two_player_engine()
	_start_to_development(engine)
	var hand_id := int(engine.state.get_player(0)["zones"]["hand"][0])
	var hash_before: String = engine.state.state_hash()
	var bad_dest := ZoneMover.move_card(engine, hand_id, "reserve", {})
	assert_false(bad_dest.get("ok", true))
	assert_eq(str(bad_dest.get("error", "")), "INVALID_EFFECT")
	var missing := ZoneMover.move_card(engine, 999999, "hand", {})
	assert_false(missing.get("ok", true))
	assert_eq(str(missing.get("error", "")), "INVALID_EFFECT")
	assert_eq(engine.state.state_hash(), hash_before, "rejected moves do not mutate state")
