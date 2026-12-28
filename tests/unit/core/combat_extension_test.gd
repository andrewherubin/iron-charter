extends "res://tests/framework/test_case.gd"
## RESET-17C combat extension acceptance tests: Breakthrough N, block-trigger window
## (Vigil), must_attack forced attackers, canonical player damage, and multi-defender APNAP.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


func _config(player_count: int = 2) -> Dictionary:
	var factions := ["industry", "military", "commerce", "government", "underworld", "military"]
	var players: Array = []
	for i in range(player_count):
		(
			players
			. append(
				{
					"name": "P%d" % (i + 1),
					"primary_faction": factions[i % factions.size()],
					"deck_config": [],
				}
			)
		)
	return {"match_id": "combat_ext", "seed": 1, "players": players}


func _start(player_count: int = 2):
	var engine = GameEngineScript.create_match(_config(player_count))
	var started: Dictionary = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(started.get("ok", false), "start_match should succeed: %s" % str(started))
	return engine


func _end_phase(engine, actor: int) -> Dictionary:
	return engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": actor, "type": "end_phase", "payload": {}}
	)


func _to_combat(engine) -> void:
	for _i in range(3):
		var result := _end_phase(engine, 0)
		assert_true(result.get("ok", false), "end_phase to combat should succeed: %s" % str(result))
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)


func _spawn_unit(engine, seat: int, iid: int, power: int, toughness: int, options: Dictionary = {}) -> void:
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card := {
		"instance_id": iid,
		"card_id": "unit_%d" % iid,
		"name": "Unit %d" % iid,
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"base_power": power,
		"base_toughness": toughness,
		"abilities": [],
		"abilities_used": {},
		"effects": [],
		"trigger": "",
		"may": false,
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"counters": {},
		"statuses": {},
	}
	for key in options.keys():
		var value = options[key]
		if value is Dictionary or value is Array:
			card[key] = value.duplicate(true)
		else:
			card[key] = value
	engine.state.card_instances[str(iid)] = card


func _self_subject_filter() -> Dictionary:
	return {
		"op": "eq",
		"left": {"op": "ref", "path": "event.subject"},
		"right": {"op": "ref", "path": "source.instance_id"},
	}


func _vigil_ability(n: int, use_event_filter: bool = false) -> Dictionary:
	var ability := {
		"kind": "triggered",
		"name": "Vigil %d" % n,
		"trigger": "unit_blocks",
		"effects":
		[
			{
				"op": "modify_stats",
				"power": -n,
				"toughness": 0,
				"duration": "until_end_of_turn",
				"target_from": "event_attacker",
			}
		],
		"once_per_turn": false,
		"timing": null,
	}
	if use_event_filter:
		ability["event_filter"] = _self_subject_filter()
	else:
		ability["condition"] = _self_subject_filter()
	return ability


func _breakthrough_keyword(n: int) -> Array:
	return [{"id": "breakthrough", "params": {"n": n}}]


func _declare_attackers(engine, actor: int, attackers: Array) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "declare_attackers",
				"payload": {"attackers": attackers},
			}
		)
	)


func _assign_blockers(engine, actor: int, assignments: Array) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "assign_blockers",
				"payload": {"assignments": assignments},
			}
		)
	)


func _skip_blocks(engine, actor: int) -> Dictionary:
	return engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": actor, "type": "skip_blocks", "payload": {}}
	)


func _resolve_combat(engine, actor: int = 0, payload: Dictionary = {}) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "resolve_combat",
				"payload": payload,
			}
		)
	)


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _damage_to_card(events: Array, target_id: int) -> int:
	var total := 0
	for raw in _events_of_type(events, "damage_dealt"):
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		var context: Dictionary = payload.get("context", {}) if payload.get("context", {}) is Dictionary else {}
		if str(context.get("target_kind", "")) == "card" and int(context.get("target_instance_id", -1)) == target_id:
			total += int(payload.get("amount", 0))
	return total


func _drain_trigger_orders(engine) -> void:
	for _i in range(16):
		var pending: Dictionary = engine.state.pending_decision
		if str(pending.get("type", "")) != "trigger_order":
			break
		var seat := int(pending.get("seat", -1))
		var result: Dictionary = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": seat,
					"type": "order_triggers",
					"payload": {"trigger_index": 0},
				}
			)
		)
		assert_true(result.get("ok", false), "trigger order should succeed: %s" % str(result))


func test_unblocked_attacker_ignores_breakthrough_and_blocked_without_keyword_keeps_legacy_excess() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 5, 5, {"keywords": _breakthrough_keyword(2)})
	_spawn_unit(engine, 1, 901, 1, 2)
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(_skip_blocks(engine, 1).get("ok", false))
	var resolved := _resolve_combat(engine)
	assert_true(resolved.get("ok", false), "resolve should succeed: %s" % str(resolved))
	assert_eq(int(engine.state.get_player(1)["life"]), 25, "unblocked attacker deals full power only")
	assert_eq(int(engine.state.get_player(0)["life"]), 30)
	# Without Breakthrough, blocked excess stays on the last blocker and never hits the player.
	var engine2 = _start()
	_spawn_unit(engine2, 0, 910, 4, 5)
	_spawn_unit(engine2, 1, 911, 1, 2)
	_to_combat(engine2)
	assert_true(_declare_attackers(engine2, 0, [{"instance_id": 910, "target_seat": 1}]).get("ok", false))
	assert_true(
		_assign_blockers(engine2, 1, [{"blocker_instance_id": 911, "attacker_instance_id": 910}]).get("ok", false)
	)
	assert_true(_resolve_combat(engine2).get("ok", false))
	assert_eq(int(engine2.state.get_player(1)["life"]), 30, "blocked attacker without Breakthrough hits no player")
	assert_true(engine2.state.get_player(1)["zones"]["graveyard"].has(911), "last blocker takes all excess")


func test_breakthrough_single_blocker_cap_and_excess_to_last_blocker() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 5, 5, {"keywords": _breakthrough_keyword(2)})
	_spawn_unit(engine, 1, 901, 1, 1)
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		_assign_blockers(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}]).get("ok", true)
	)
	var resolved := _resolve_combat(engine)
	assert_true(resolved.get("ok", false), "resolve should succeed: %s" % str(resolved))
	assert_eq(int(engine.state.get_player(1)["life"]), 28, "Breakthrough 2 deals min(2, excess) to player")
	assert_true(engine.state.get_player(1)["zones"]["graveyard"].has(901), "blocker takes lethal plus excess 2")
	var damage_events: Array = _events_of_type(resolved.get("events", []), "damage_dealt")
	var player_event: Dictionary = {}
	for raw in damage_events:
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		if (
			int(payload.get("target_seat", -1)) == 1
			and str(payload.get("context", {}).get("target_kind", "")) == "player"
		):
			player_event = payload
	assert_false(player_event.is_empty(), "Breakthrough damage emits damage_dealt for the player")
	assert_eq(int(player_event.get("amount", -1)), 2)
	assert_eq(str(player_event.get("context", {}).get("kind", "")), "combat")
	assert_eq(int(player_event.get("attacker_instance_id", -1)), 900)
	assert_true(_events_of_type(resolved.get("events", []), "life_lost").is_empty(), "damage is not life loss")


func test_breakthrough_power_within_lethal_deals_no_player_damage() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 4, 5, {"keywords": _breakthrough_keyword(2)})
	_spawn_unit(engine, 1, 901, 1, 2)
	_spawn_unit(engine, 1, 902, 1, 2)
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		(
			_assign_blockers(
				engine,
				1,
				[
					{"blocker_instance_id": 901, "attacker_instance_id": 900},
					{"blocker_instance_id": 902, "attacker_instance_id": 900},
				]
			)
			. get("ok", false)
		)
	)
	var resolved := _resolve_combat(engine)
	assert_true(resolved.get("ok", false))
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "no excess when power <= total lethal")
	assert_eq(int(_damage_to_card(resolved.get("events", []), 901)), 2)
	assert_eq(int(_damage_to_card(resolved.get("events", []), 902)), 2)


func test_breakthrough_multi_blocker_lethal_first_uses_marked_damage_and_order() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 7, 7, {"keywords": _breakthrough_keyword(2)})
	# Blocker A has 3 toughness with 1 damage already marked -> lethal is 2.
	_spawn_unit(engine, 1, 901, 1, 3, {"damage": 1})
	_spawn_unit(engine, 1, 902, 1, 2)
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		(
			_assign_blockers(
				engine,
				1,
				[
					{"blocker_instance_id": 901, "attacker_instance_id": 900},
					{"blocker_instance_id": 902, "attacker_instance_id": 900},
				]
			)
			. get("ok", false)
		)
	)
	var resolved := _resolve_combat(engine, 0, {"attacker_orders": {"900": [901, 902]}})
	assert_true(resolved.get("ok", false), "resolve should succeed: %s" % str(resolved))
	# L = (3-1) + 2 = 4; X = 7 - 4 = 3; min(2, 3) = 2 to player, 1 excess to last blocker B.
	assert_eq(int(engine.state.get_player(1)["life"]), 28)
	assert_true(engine.state.get_player(1)["zones"]["graveyard"].has(901), "blocker A dies at marked lethal")
	assert_true(engine.state.get_player(1)["zones"]["graveyard"].has(902), "blocker B takes lethal + excess")
	assert_eq(int(_damage_to_card(resolved.get("events", []), 901)), 2, "A assigned lethal 2 (plus 1 marked)")
	assert_eq(int(_damage_to_card(resolved.get("events", []), 902)), 3, "B assigned lethal 2 + excess 1")
	# Reverse order: B first (2 lethal), A second (2 lethal + 1 excess = 3 + 1 marked = destroyed).
	var engine2 = _start()
	_spawn_unit(engine2, 0, 900, 7, 7, {"keywords": _breakthrough_keyword(2)})
	_spawn_unit(engine2, 1, 901, 1, 3, {"damage": 1})
	_spawn_unit(engine2, 1, 902, 1, 2)
	_to_combat(engine2)
	assert_true(_declare_attackers(engine2, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		(
			_assign_blockers(
				engine2,
				1,
				[
					{"blocker_instance_id": 901, "attacker_instance_id": 900},
					{"blocker_instance_id": 902, "attacker_instance_id": 900},
				]
			)
			. get("ok", false)
		)
	)
	var resolved2 := _resolve_combat(engine2, 0, {"attacker_orders": {"900": [902, 901]}})
	assert_true(resolved2.get("ok", false))
	assert_eq(int(engine2.state.get_player(1)["life"]), 28)
	assert_true(engine2.state.get_player(1)["zones"]["graveyard"].has(902), "first ordered blocker dies")
	assert_eq(int(_damage_to_card(resolved2.get("events", []), 902)), 2, "B assigned lethal 2 first")
	assert_eq(
		int(_damage_to_card(resolved2.get("events", []), 901)), 3, "A assigned lethal 2 + excess 1 (plus 1 marked)"
	)


func test_vigil_reduces_power_before_damage_and_breakthrough_uses_final_power() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 5, 5, {"keywords": _breakthrough_keyword(2)})
	_spawn_unit(engine, 1, 901, 1, 2, {"abilities": [_vigil_ability(2)]})
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	var block := _assign_blockers(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}])
	assert_true(block.get("ok", false), "block should succeed: %s" % str(block))
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve", "block window closes before damage")
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), 3, "Vigil 2 applied -2 power before damage")
	var resolved := _resolve_combat(engine)
	assert_true(resolved.get("ok", false), "resolve should succeed: %s" % str(resolved))
	# Final power 3 vs lethal 2: X = 1, Breakthrough 2 -> player takes 1; blocker takes 2 lethal.
	assert_eq(int(engine.state.get_player(1)["life"]), 29, "Breakthrough uses Vigil-reduced final power")
	assert_true(engine.state.get_player(1)["zones"]["graveyard"].has(901), "blocker takes lethal 2 and dies")
	var events: Array = resolved.get("events", [])
	var block_events: Array = _events_of_type(block.get("events", []), "unit_blocks")
	assert_eq(block_events.size(), 1)
	var first_damage_seq := -1
	var vigiled_power := -1
	for ev in events:
		if ev is Dictionary and str((ev as Dictionary).get("type", "")) == "damage_dealt" and first_damage_seq < 0:
			first_damage_seq = int((ev as Dictionary).get("seq", 0))
			vigiled_power = int(engine.state.card_instances["900"].get("power", 0))
	assert_true(first_damage_seq >= 0 and vigiled_power == 3, "damage calculated after Vigil modifier")


func test_vigil_stacks_additively_uses_trigger_order_and_can_go_below_zero() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 3, 5, {"keywords": _breakthrough_keyword(1)})
	_spawn_unit(engine, 1, 901, 1, 3, {"abilities": [_vigil_ability(2)]})
	_spawn_unit(engine, 1, 902, 1, 3, {"abilities": [_vigil_ability(2, true)]})
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	var block := _assign_blockers(
		engine,
		1,
		[
			{"blocker_instance_id": 901, "attacker_instance_id": 900},
			{"blocker_instance_id": 902, "attacker_instance_id": 900},
		]
	)
	assert_true(block.get("ok", false), "multi-block should succeed: %s" % str(block))
	assert_eq(
		str(engine.state.pending_decision.get("type", "")),
		"trigger_order",
		"two Vigil triggers from one player prompt existing trigger-order choice"
	)
	_drain_trigger_orders(engine)
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve", "combat restored after trigger order")
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), -1, "Vigil stacks additively below zero")
	var resolved := _resolve_combat(engine)
	assert_true(resolved.get("ok", false), "resolve should succeed: %s" % str(resolved))
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "negative power deals 0 damage")
	assert_eq(int(engine.state.card_instances["901"].get("damage", 0)), 0, "0 floor prevents blocker damage")
	assert_eq(int(engine.state.card_instances["902"].get("damage", 0)), 0)
	assert_eq(int(engine.state.card_instances["900"].get("damage", 0)), 2, "both blockers deal 1 power back")


func test_attacker_removed_before_block_trigger_resolution_makes_vigil_and_damage_fizzle() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 5, 5, {"keywords": _breakthrough_keyword(2)})
	_spawn_unit(engine, 1, 901, 1, 3, {"abilities": [_vigil_ability(2)]})
	_spawn_unit(engine, 1, 902, 1, 3, {"abilities": [_vigil_ability(2)]})
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		(
			_assign_blockers(
				engine,
				1,
				[
					{"blocker_instance_id": 901, "attacker_instance_id": 900},
					{"blocker_instance_id": 902, "attacker_instance_id": 900},
				]
			)
			. get("ok", false)
		)
	)
	assert_eq(str(engine.state.pending_decision.get("type", "")), "trigger_order", "window waits on trigger order")
	var attacker: Dictionary = engine.state.card_instances["900"]
	attacker["zone"] = "graveyard"
	engine.state.get_player(0)["zones"]["battlefield"].erase(900)
	engine.state.get_player(0)["zones"]["graveyard"].append(900)
	_drain_trigger_orders(engine)
	assert_true(engine.state.temporary_effects.is_empty(), "Vigil trigger does nothing when attacker left play")
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve", "combat window resumes after fizzle")
	assert_true(_resolve_combat(engine).get("ok", false))
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "removed attacker deals no damage")
	assert_eq(int(engine.state.card_instances["901"].get("damage", 0)), 0)
	assert_eq(int(engine.state.card_instances["902"].get("damage", 0)), 0)


func test_vigil_source_leaving_and_attacker_no_longer_attacking_fizzle() -> void:
	# Source leaves before resolution: only the surviving blocker's Vigil applies.
	var engine = _start()
	_spawn_unit(engine, 0, 900, 5, 5)
	_spawn_unit(engine, 1, 901, 1, 3, {"abilities": [_vigil_ability(2)]})
	_spawn_unit(engine, 1, 902, 1, 3, {"abilities": [_vigil_ability(2)]})
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		(
			_assign_blockers(
				engine,
				1,
				[
					{"blocker_instance_id": 901, "attacker_instance_id": 900},
					{"blocker_instance_id": 902, "attacker_instance_id": 900},
				]
			)
			. get("ok", false)
		)
	)
	var source_card: Dictionary = engine.state.card_instances["901"]
	source_card["zone"] = "graveyard"
	engine.state.get_player(1)["zones"]["battlefield"].erase(901)
	engine.state.get_player(1)["zones"]["graveyard"].append(901)
	_drain_trigger_orders(engine)
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), 3, "only surviving Vigil -2 applied")
	# Attacker still on battlefield but no longer in combat declarations -> target fizzles.
	assert_true(_resolve_combat(engine).get("ok", false))
	var engine2 = _start()
	_spawn_unit(engine2, 0, 910, 5, 5)
	_spawn_unit(engine2, 1, 911, 1, 3, {"abilities": [_vigil_ability(2)]})
	_spawn_unit(engine2, 1, 912, 1, 3, {"abilities": [_vigil_ability(2)]})
	_to_combat(engine2)
	assert_true(_declare_attackers(engine2, 0, [{"instance_id": 910, "target_seat": 1}]).get("ok", false))
	assert_true(
		(
			_assign_blockers(
				engine2,
				1,
				[
					{"blocker_instance_id": 911, "attacker_instance_id": 910},
					{"blocker_instance_id": 912, "attacker_instance_id": 910},
				]
			)
			. get("ok", false)
		)
	)
	var deferred: Dictionary = engine2.state.deferred_combat
	var remaining: Array = []
	for raw_decl in deferred.get("declarations", []):
		if raw_decl is Dictionary and int((raw_decl as Dictionary).get("instance_id", -1)) != 910:
			remaining.append(raw_decl)
	deferred["declarations"] = remaining
	engine2.state.deferred_combat = deferred
	_drain_trigger_orders(engine2)
	assert_eq(
		int(engine2.state.card_instances["910"].get("power", 0)), 5, "Vigil fizzles if attacker no longer attacking"
	)
	assert_true(_resolve_combat(engine2).get("ok", false))
	assert_eq(int(engine2.state.get_player(1)["life"]), 30, "non-attacking card deals no combat damage")


func test_unit_blocked_trigger_resolves_in_pre_damage_window() -> void:
	var engine = _start()
	var blocked_trigger := {
		"kind": "triggered",
		"name": "Blocked Shrink",
		"trigger": "unit_blocked",
		"effects":
		[
			{
				"op": "modify_stats",
				"power": -1,
				"toughness": 0,
				"duration": "until_end_of_turn",
				"target_from": "event_attacker",
			}
		],
		"once_per_turn": false,
		"timing": null,
	}
	_spawn_unit(engine, 0, 900, 4, 4, {"abilities": [blocked_trigger]})
	_spawn_unit(engine, 1, 901, 1, 4)
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		_assign_blockers(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}]).get("ok", false)
	)
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), 3, "unit_blocked window applies before damage")
	assert_true(_resolve_combat(engine).get("ok", false))
	assert_eq(int(engine.state.card_instances["901"].get("damage", 0)), 3, "blocker takes reduced power 3")
	assert_true(engine.state.get_player(1)["zones"]["battlefield"].has(901))


func test_breakthrough_player_damage_uses_canonical_ward_absorption_path() -> void:
	# RESET-17C routes Breakthrough through EffectExecutor.apply_damage_to_player, so
	# RESET-17A Ward absorbs 1-for-1 (ordinary damage, not life loss).
	var engine = _start()
	var p2: Dictionary = engine.state.get_player(1)
	DerivedState.add_player_counter(engine, p2, "ward", 2, [], {"seat": 1, "reason": "test"})
	_spawn_unit(engine, 0, 900, 5, 5, {"keywords": _breakthrough_keyword(3)})
	_spawn_unit(engine, 1, 901, 1, 1)
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		_assign_blockers(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}]).get("ok", false)
	)
	var resolved := _resolve_combat(engine)
	assert_true(resolved.get("ok", false), "resolve should succeed: %s" % str(resolved))
	# 5 power, lethal 1 -> X = 4, Breakthrough 3 -> 3 to player; 2 absorbed by Ward, 1 life lost.
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 0, "Ward absorbed 2 of the 3 breakthrough damage")
	assert_eq(int(p2["life"]), 29, "remaining 1 damage reduces life")
	var absorbed := _events_of_type(resolved.get("events", []), "ward_absorbed")
	assert_eq(absorbed.size(), 1, "canonical ward_absorbed event fires for Breakthrough player damage")
	var damage_events: Array = _events_of_type(resolved.get("events", []), "damage_dealt")
	var saw_player_damage := false
	for raw in damage_events:
		var payload: Dictionary = (raw as Dictionary).get("payload", {})
		if (
			int(payload.get("target_seat", -1)) == 1
			and str(payload.get("context", {}).get("target_kind", "")) == "player"
		):
			saw_player_damage = true
			assert_eq(int(payload.get("amount", 0)), 3)
			assert_eq(str(payload.get("context", {}).get("kind", "")), "combat")
			assert_eq(int(payload.get("context", {}).get("ward_absorbed", -1)), 2)
	assert_true(saw_player_damage, "canonical combat damage event emitted for breakthrough")
	assert_true(_events_of_type(resolved.get("events", []), "life_lost").is_empty(), "not life loss")


func test_must_attack_forced_attacker_validation_and_legal_actions() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 2, 2, {"capability_flags": ["must_attack"]})
	_spawn_unit(engine, 0, 901, 2, 2)
	_spawn_unit(engine, 1, 902, 1, 1)
	_to_combat(engine)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var has_end_phase := false
	var attack_actions: Array = []
	for raw in legal:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "end_phase":
			has_end_phase = true
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "declare_attackers":
			attack_actions.append(raw)
	assert_false(has_end_phase, "no-attack end_phase path unavailable while able must_attack unit exists")
	assert_true(attack_actions.size() > 0, "legal attack declarations exist")
	for action in attack_actions:
		var included_forced := false
		for entry in (action.get("payload", {}) as Dictionary).get("attackers", []):
			if entry is Dictionary and int((entry as Dictionary).get("instance_id", -1)) == 900:
				included_forced = true
		assert_true(included_forced, "every legal attack declaration includes the must_attack unit")
	# Reject declaration that omits forced attacker; reject end_phase; no mutation on rejection.
	var hash_before: String = engine.state.state_hash()
	var missing := _declare_attackers(engine, 0, [{"instance_id": 901, "target_seat": 1}])
	assert_false(missing.get("ok", true), "missing forced attacker must be rejected")
	assert_eq(str(missing.get("error", "")), "MUST_ATTACK_REQUIRED")
	var end_rejected := _end_phase(engine, 0)
	assert_false(end_rejected.get("ok", true), "ending combat with must_attack unit must be rejected")
	assert_eq(str(end_rejected.get("error", "")), "MUST_ATTACK_REQUIRED")
	assert_eq(engine.state.state_hash(), hash_before, "rejections do not mutate state")
	var declared := _declare_attackers(
		engine,
		0,
		[
			{"instance_id": 900, "target_seat": 1},
			{"instance_id": 901, "target_seat": 1},
		]
	)
	assert_true(declared.get("ok", false), "declaration with forced attacker succeeds: %s" % str(declared))
	# Summoning-sick forced unit is not able to attack, so end_phase is legal again.
	var engine2 = _start()
	_spawn_unit(engine2, 0, 910, 2, 2, {"capability_flags": ["must_attack"], "summoning_sick": true})
	_spawn_unit(engine2, 1, 911, 1, 1)
	_to_combat(engine2)
	var end_ok := _end_phase(engine2, 0)
	assert_true(end_ok.get("ok", false), "sick must_attack unit does not block end_phase: %s" % str(end_ok))
	# Pinned forced unit is not able to attack either.
	var engine3 = _start()
	_spawn_unit(engine3, 0, 920, 2, 2, {"capability_flags": ["must_attack"], "statuses": {"pinned": true}})
	_spawn_unit(engine3, 1, 921, 1, 1)
	_to_combat(engine3)
	assert_true(_end_phase(engine3, 0).get("ok", false), "pinned must_attack unit does not block end_phase")


func test_multi_defender_block_window_waits_for_all_defenders_then_resolves_apnap() -> void:
	var engine = _start(3)
	_spawn_unit(engine, 0, 900, 4, 4)
	_spawn_unit(engine, 0, 901, 4, 4)
	_spawn_unit(engine, 1, 911, 1, 3, {"abilities": [_vigil_ability(2)]})
	_spawn_unit(engine, 2, 912, 1, 3, {"abilities": [_vigil_ability(2)]})
	_to_combat(engine)
	assert_true(
		(
			_declare_attackers(
				engine,
				0,
				[
					{"instance_id": 900, "target_seat": 1},
					{"instance_id": 901, "target_seat": 2},
				]
			)
			. get("ok", false)
		)
	)
	assert_true(
		_assign_blockers(engine, 1, [{"blocker_instance_id": 911, "attacker_instance_id": 900}]).get("ok", false)
	)
	assert_eq(
		int(engine.state.card_instances["900"].get("power", 0)),
		4,
		"block window waits until all defenders have declared blockers"
	)
	var skip := _skip_blocks(engine, 2)
	assert_true(skip.get("ok", false), "P3 skip should close the block window: %s" % str(skip))
	# P3 skipped blocking, so only P2's Vigil resolves; P1's attacker 900 shrinks to 2, 901 stays 4.
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), 2, "P2 Vigil applied after window closes")
	assert_eq(int(engine.state.card_instances["901"].get("power", 0)), 4, "unblocked attacker unaffected by Vigil")
	assert_eq(str(engine.state.pending_decision.get("step", "")), "resolve")
	assert_true(_resolve_combat(engine).get("ok", false))
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "blocked attacker deals no player damage here")
	assert_eq(int(engine.state.get_player(2)["life"]), 26, "unblocked attacker 901 deals 4 to P3")
	# Both defenders blocking: both Vigil triggers resolve in APNAP order (P2 then P3).
	var engine2 = _start(3)
	_spawn_unit(engine2, 0, 900, 4, 4)
	_spawn_unit(engine2, 0, 901, 4, 4)
	_spawn_unit(engine2, 1, 911, 1, 3, {"abilities": [_vigil_ability(2)]})
	_spawn_unit(engine2, 2, 912, 1, 3, {"abilities": [_vigil_ability(2)]})
	_to_combat(engine2)
	assert_true(
		(
			_declare_attackers(
				engine2,
				0,
				[
					{"instance_id": 900, "target_seat": 1},
					{"instance_id": 901, "target_seat": 2},
				]
			)
			. get("ok", false)
		)
	)
	assert_true(
		_assign_blockers(engine2, 1, [{"blocker_instance_id": 911, "attacker_instance_id": 900}]).get("ok", false)
	)
	assert_eq(int(engine2.state.card_instances["900"].get("power", 0)), 4)
	assert_true(
		_assign_blockers(engine2, 2, [{"blocker_instance_id": 912, "attacker_instance_id": 901}]).get("ok", false)
	)
	assert_eq(int(engine2.state.card_instances["900"].get("power", 0)), 2, "both defenders' Vigil applied")
	assert_eq(int(engine2.state.card_instances["901"].get("power", 0)), 2)
	assert_true(_resolve_combat(engine2).get("ok", false))
	assert_eq(int(engine2.state.get_player(1)["life"]), 30)
	assert_eq(int(engine2.state.get_player(2)["life"]), 30)


func test_vigil_keyword_metadata_alone_triggers_in_block_window() -> void:
	var engine = _start()
	_spawn_unit(engine, 0, 900, 5, 5)
	_spawn_unit(engine, 1, 901, 1, 5, {"keywords": [{"id": "vigil", "params": {"n": 2}}]})
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		_assign_blockers(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}]).get("ok", false)
	)
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), 3, "keyword metadata Vigil applied")
	assert_true(_resolve_combat(engine).get("ok", false))
	assert_eq(int(engine.state.get_player(1)["life"]), 30)
	assert_eq(int(engine.state.card_instances["901"].get("damage", 0)), 3)


func _read_json_file(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


func test_reset16_vigil_and_breakthrough_templates_execute_in_combat() -> void:
	var parsed = _read_json_file("res://data/generations/gen-01/compiled/dev/keywords.json")
	assert_true(parsed is Array, "compiled dev keywords should load")
	var by_id: Dictionary = {}
	for raw in parsed as Array:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("id", ""))] = raw
	assert_true(by_id.has("vigil") and by_id.has("breakthrough"))
	var vigil_v2: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(by_id["vigil"], {"n": 2})[0]
	var breakthrough_v2: Dictionary = (
		ContentRuntimeScript.expand_v2_keyword_template(by_id["breakthrough"], {"n": 2})[0]
	)
	var vigil_runtime: Dictionary = (
		ContentRuntimeScript
		. card_def_to_runtime(
			{
				"schema_version": 2,
				"id": "vigil_probe",
				"name": "Vigil Probe",
				"type": "unit",
				"factions": ["military"],
				"cost": {"generic": 0, "pips": {}},
				"stats": {"power": 1, "toughness": 3},
				"abilities": [vigil_v2],
				"keyword_expansion": "literal",
				"keywords": [{"id": "vigil", "params": {"n": 2}}],
			}
		)
	)
	var breakthrough_runtime: Dictionary = (
		ContentRuntimeScript
		. card_def_to_runtime(
			{
				"schema_version": 2,
				"id": "breakthrough_probe",
				"name": "Breakthrough Probe",
				"type": "unit",
				"factions": ["industry"],
				"cost": {"generic": 0, "pips": {}},
				"stats": {"power": 6, "toughness": 5},
				"abilities": [breakthrough_v2],
				"keyword_expansion": "literal",
				"keywords": [{"id": "breakthrough", "params": {"n": 2}}],
			}
		)
	)
	var engine = _start()
	_spawn_unit(engine, 0, 900, 6, 5, {"abilities": breakthrough_runtime["abilities"]})
	_spawn_unit(engine, 1, 901, 1, 3, {"abilities": vigil_runtime["abilities"]})
	_to_combat(engine)
	assert_true(_declare_attackers(engine, 0, [{"instance_id": 900, "target_seat": 1}]).get("ok", false))
	assert_true(
		_assign_blockers(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}]).get("ok", false)
	)
	assert_eq(int(engine.state.card_instances["900"].get("power", 0)), 4, "RESET-16 Vigil 2 template reduces power")
	assert_true(_resolve_combat(engine).get("ok", false))
	# Final power 4 vs lethal 3 -> X=1; RESET-16 Breakthrough 2 gives 1 to player.
	assert_eq(int(engine.state.get_player(1)["life"]), 29, "RESET-16 Breakthrough template deals capped excess")
	assert_true(engine.state.get_player(1)["zones"]["graveyard"].has(901), "blocker takes lethal 3")


func test_content_keyword_refs_normalize_for_combat_extension() -> void:
	var legacy_def := {
		"id": "legacy_bt",
		"name": "Legacy BT",
		"type": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 2, "toughness": 2},
		"keywords": [{"id": "breakthrough", "amount": 2}],
		"abilities": [],
	}
	var v2_def := {
		"schema_version": 2,
		"id": "v2_bt",
		"name": "V2 BT",
		"type": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 2, "toughness": 2},
		"keywords": [{"id": "breakthrough", "params": {"n": 2}}],
		"abilities": [],
	}
	var legacy_rt := ContentRuntimeScript.card_def_to_runtime(legacy_def)
	var v2_rt := ContentRuntimeScript.card_def_to_runtime(v2_def)
	assert_eq(legacy_rt.get("keywords", []), v2_rt.get("keywords", []), "keyword refs normalize identically")
	assert_eq(CombatModifiers.breakthrough_amount(legacy_rt), 2)
	assert_eq(CombatModifiers.breakthrough_amount(v2_rt), 2)
	var config := {
		"match_id": "keyword_cfg",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "military", "deck_config": [v2_rt]},
			{"name": "P2", "primary_faction": "industry", "deck_config": []},
		],
	}
	var engine = GameEngineScript.create_match(config)
	var hand_id := int(engine.state.get_player(0)["zones"]["hand"][0])
	var card: Dictionary = engine.state.card_instances[str(hand_id)]
	assert_eq(CombatModifiers.breakthrough_amount(card), 2, "card instance preserves normalized keyword refs")
