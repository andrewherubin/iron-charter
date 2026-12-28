extends "res://tests/framework/test_case.gd"
## Deterministic regression coverage for sacrifice mechanics:
## sacrifice effect op, zone/Leader/token rules, sacrifice triggers,
## scopes, each, invalid targets, source self-sacrifice, telemetry, determinism.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const EffectExecutorScript = preload("res://src/core/effect_executor.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")

const WORKER_TOKEN_ID := "ind_worker_token"


func _token_defs() -> Dictionary:
	return (
		ContentRuntimeScript
		. token_defs_to_runtime(
			[
				{
					"id": WORKER_TOKEN_ID,
					"name": "Foundry Worker",
					"factions": ["industry"],
					"power": 1,
					"toughness": 1,
					"abilities": [],
				},
			]
		)
	)


func _unit_card(card_id: String, faction: String, power: int = 1, toughness: int = 1) -> Dictionary:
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


func _directive_card(card_id: String, faction: String, effects: Array) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "directive",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"effects": effects,
	}


func _deck_of(card: Dictionary, count: int = 12) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(card.duplicate(true))
	return deck


func _player(player_name: String, faction: String, deck: Array, extra: Dictionary = {}) -> Dictionary:
	var player := {"name": player_name, "primary_faction": faction, "deck_config": deck}
	for key in extra.keys():
		player[key] = extra[key]
	return player


func _create_engine(players: Array, seed_value: int = 321) -> GameEngine:
	var config := {
		"match_id": "sacrifice",
		"seed": seed_value,
		"first_player_seat": 0,
		"token_defs": _token_defs(),
		"players": players,
	}
	var engine = GameEngineScript.create_match(config)
	assert_eq(engine.state.phase, GameStateScript.Phase.SETUP, "match config should be accepted")
	return engine


func _two_player_engine(
	p1_deck: Array, p2_deck: Array, p1_faction: String = "industry", p2_faction: String = "military"
) -> GameEngine:
	return _create_engine(
		[
			_player("P1", p1_faction, p1_deck),
			_player("P2", p2_faction, p2_deck),
		]
	)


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


func _start_to_development(engine) -> void:
	_require_ok(engine, 0, "start_match", {})
	_require_ok(engine, 0, "end_phase", {})
	_require_ok(engine, 0, "end_phase", {})
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT, "P1 should be in development")


func _find_in_hand(engine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


func _spawn_permanent(
	engine, seat: int, card_id: String, kind: String = "unit", power: int = 2, toughness: int = 2, abilities: Array = []
) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": kind,
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"abilities": abilities,
	}
	if kind == "unit":
		config["power"] = power
		config["toughness"] = toughness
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


func _spawn_unit(engine, seat: int, card_id: String, power: int = 2, toughness: int = 2, abilities: Array = []) -> int:
	return _spawn_permanent(engine, seat, card_id, "unit", power, toughness, abilities)


func _spawn_infrastructure(engine, seat: int, card_id: String, abilities: Array = []) -> int:
	return _spawn_permanent(engine, seat, card_id, "infrastructure", 0, 0, abilities)


func _spawn_watcher(engine, seat: int, card_id: String, trigger: String, effects: Array, condition = null) -> int:
	var ability := {"kind": "triggered", "name": "Watcher", "trigger": trigger, "effects": effects}
	if condition != null:
		ability["condition"] = condition
	return _spawn_unit(engine, seat, card_id, 1, 3, [ability])


func _place_operation(engine, seat: int, trigger: String, effects: Array) -> int:
	var config := {
		"card_id": "op_watch",
		"name": "Op Watch",
		"kind": "operation",
		"factions": [str(engine.state.get_player(seat).get("primary_faction", "industry"))],
		"cost": {"generic": 0, "pips": {}},
		"trigger": trigger,
		"effects": effects,
	}
	var runtime: Dictionary = (
		ContentRuntimeScript
		. card_def_to_runtime(
			{
				"id": "op_watch",
				"name": "Op Watch",
				"type": "operation",
				"factions": [str(engine.state.get_player(seat).get("primary_faction", "industry"))],
				"cost": {"generic": 0, "pips": {}},
				"abilities":
				[
					{
						"kind": "triggered",
						"name": "Watch",
						"trigger": trigger,
						"condition": null,
						"effects": effects,
					}
				],
			}
		)
	)
	assert_eq(str(runtime.get("trigger", "")), trigger, "operation runtime trigger should compile")
	var instance_id: int = engine._create_card_instance(seat, config, "operation_zone")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["operation_zone"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "operation_zone"
	card["face_up"] = false
	return instance_id


func _play_directive(engine, seat: int, card_id: String, targets: Array = []) -> Dictionary:
	var instance_id := _find_in_hand(engine, seat, card_id)
	assert_true(instance_id >= 0, "%s should be in seat %d hand" % [card_id, seat])
	var payload := {"instance_id": instance_id, "payment": {}}
	if not targets.is_empty():
		payload["targets"] = targets
	return _require_ok(engine, seat, "play_directive", payload)


func _apply_direct(
	engine, actor: int, effect: Dictionary, target: Dictionary = {}, source: Dictionary = {}, context: Dictionary = {}
) -> Dictionary:
	var events: Array = []
	var result := EffectExecutorScript.apply_effect(engine, actor, effect, source, events, target, context)
	result["events"] = events
	return result


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _event_of_type(events: Array, event_type: String) -> Dictionary:
	var found := _events_of_type(events, event_type)
	return found[0] if not found.is_empty() else {}


func _deploy_test_leader(engine, seat: int) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	var leader_id := int(player.get("leader", {}).get("instance_id", -1))
	if leader_id < 0:
		return
	engine._remove_from_zone(player, "leader_zone", leader_id)
	engine._add_to_zone(player, "battlefield", leader_id)
	var card: Dictionary = engine.state.card_instances[str(leader_id)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0


func test_content_runtime_preserves_sacrifice_effect_and_trigger_vocabulary() -> void:
	var directive_def := {
		"id": "test_sac_dir",
		"name": "Sacrifice Dir",
		"type": "directive",
		"factions": ["underworld"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Sacrifice a unit.",
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Sac",
				"timing": "development",
				"effects":
				[
					{"op": "sacrifice", "target": {"scope": "friendly_unit"}},
					{"op": "draw_cards", "count": 1},
				],
			}
		],
	}
	var directive_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(directive_def)
	var directive_fx: Array = directive_rt.get("effects", [])
	assert_eq(directive_fx.size(), 2)
	assert_eq(str((directive_fx[0] as Dictionary).get("op", "")), "sacrifice")
	assert_eq(str((directive_fx[0] as Dictionary).get("target", {}).get("scope", "")), "friendly_unit")
	var unit_def := {
		"id": "test_sac_unit",
		"name": "Sac Unit",
		"type": "unit",
		"factions": ["underworld"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 1},
		"rules_text": "Whenever you sacrifice a non-token unit, draw a card.",
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Harvest",
				"trigger": "unit_sacrificed",
				"condition": "sacrificed_nontoken",
				"effects": [{"op": "draw_cards", "count": 1}],
			},
		],
	}
	var unit_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(unit_def)
	var abilities: Array = unit_rt.get("abilities", [])
	assert_eq(abilities.size(), 1)
	assert_eq(str((abilities[0] as Dictionary).get("trigger", "")), "unit_sacrificed")
	assert_eq(str((abilities[0] as Dictionary).get("condition", "")), "sacrificed_nontoken")
	var operation_def := {
		"id": "test_sac_op",
		"name": "Sac Op",
		"type": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"rules_text": "When a permanent is sacrificed, gain 1 life.",
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Watch",
				"trigger": "permanent_sacrificed",
				"condition": null,
				"effects": [{"op": "gain_life", "amount": 1}],
			}
		],
	}
	var op_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(operation_def)
	assert_eq(str(op_rt.get("trigger", "")), "permanent_sacrificed")
	assert_eq(str((op_rt.get("effects", [])[0] as Dictionary).get("op", "")), "gain_life")
	var leader_def := {
		"id": "test_sac_leader",
		"name": "Sac Leader",
		"faction": "industry",
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 2, "toughness": 2},
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Watch",
				"trigger": "leader_sacrificed",
				"condition": null,
				"effects": [{"op": "draw_cards", "count": 1}],
			}
		],
	}
	var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(leader_def)
	assert_eq(str((leader_rt.get("abilities", [])[0] as Dictionary).get("trigger", "")), "leader_sacrificed")


func test_sacrifice_own_unit_goes_to_graveyard_and_emits_only_sacrifice_events() -> void:
	var sac_dir := _directive_card("dir_sac", "underworld", [{"op": "sacrifice", "target": {"scope": "friendly_unit"}}])
	var engine = _two_player_engine(_deck_of(sac_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var victim := _spawn_unit(engine, 0, "own_unit", 2, 2)
	var watcher_sac := _spawn_watcher(engine, 0, "watcher_sac", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	_spawn_watcher(engine, 0, "watcher_destroy", "unit_destroyed", [{"op": "draw_cards", "count": 1}])
	var p1: Dictionary = engine.state.get_player(0)
	var p1_deck_before: int = p1["zones"]["deck"].size()
	var p1_card: Dictionary = engine.state.card_instances[str(victim)]
	p1_card["damage"] = 1
	p1_card["committed"] = true
	p1_card["ready"] = false
	p1_card["summoning_sick"] = true
	var result := _play_directive(engine, 0, "dir_sac", [{"instance_id": victim}])
	var events: Array = result.get("events", [])
	assert_false(p1["zones"]["battlefield"].has(victim), "sacrificed unit should leave battlefield")
	assert_true(p1["zones"]["graveyard"].has(victim), "non-token unit should enter graveyard")
	assert_eq(str(p1_card.get("zone", "")), "graveyard", "card zone updated to graveyard")
	assert_eq(int(p1_card.get("damage", -1)), 0, "sacrificed unit damage reset")
	assert_false(bool(p1_card.get("committed", true)), "sacrificed unit committed reset")
	assert_false(bool(p1_card.get("ready", true)), "sacrificed unit ready reset")
	assert_false(bool(p1_card.get("summoning_sick", true)), "sacrificed unit summoning sick reset")
	var sac_events := _events_of_type(events, "unit_sacrificed")
	assert_eq(sac_events.size(), 1, "one unit_sacrificed event")
	var payload: Dictionary = (sac_events[0] as Dictionary).get("payload", {})
	assert_eq(int((sac_events[0] as Dictionary).get("actor", -1)), 0)
	assert_eq(int(payload.get("instance_id", -1)), victim)
	assert_eq(str(payload.get("card_id", "")), "own_unit")
	assert_eq(str(payload.get("kind", "")), "unit")
	assert_eq(str(payload.get("context", {}).get("source_kind", "")), "sacrifice")
	assert_false(bool(payload.get("token", true)), "non-token sacrifice event marks token false")
	assert_eq(int(payload.get("controller_seat", -1)), 0)
	assert_eq(int(payload.get("owner_seat", -1)), 0)
	assert_eq(_events_of_type(events, "unit_destroyed").size(), 0, "sacrifice must not emit unit_destroyed")
	assert_eq(_events_of_type(events, "permanent_destroyed").size(), 0, "sacrifice must not emit permanent_destroyed")
	assert_eq(_events_of_type(events, "leader_destroyed").size(), 0, "sacrifice must not emit leader_destroyed")
	var resolved := _events_of_type(events, "ability_trigger_resolved")
	assert_eq(resolved.size(), 1, "unit_sacrificed watcher should resolve once")
	var resolved_payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_eq(str(resolved_payload.get("card_id", "")), "watcher_sac")
	assert_eq(str(resolved_payload.get("trigger", "")), "unit_sacrificed")
	assert_eq(int(p1["zones"]["deck"].size()), p1_deck_before - 1, "watcher draw resolved")
	assert_true(p1["zones"]["battlefield"].has(watcher_sac), "watcher survives")
	assert_eq(_events_of_type(events, "ability_trigger_failed").size(), 0)


func test_token_sacrifice_vanishes_and_sacrificed_nontoken_condition_filters() -> void:
	var sac_dir := _directive_card("dir_sac", "industry", [{"op": "sacrifice", "target": {"scope": "friendly_unit"}}])
	var engine = _two_player_engine(_deck_of(sac_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var token_id := TokenHelperScript.create_token(engine, 0, WORKER_TOKEN_ID)
	assert_true(token_id > 0, "token should be created")
	_spawn_watcher(
		engine, 0, "watcher_condition", "unit_sacrificed", [{"op": "draw_cards", "count": 1}], "sacrificed_nontoken"
	)
	var p1: Dictionary = engine.state.get_player(0)
	var p1_deck_before: int = p1["zones"]["deck"].size()
	var result := _play_directive(engine, 0, "dir_sac", [{"instance_id": token_id}])
	var events: Array = result.get("events", [])
	assert_false(p1["zones"]["battlefield"].has(token_id), "sacrificed token should leave battlefield")
	assert_false(p1["zones"]["graveyard"].has(token_id), "token must not enter graveyard")
	assert_false(engine.state.card_instances.has(str(token_id)), "token card instance should be erased")
	var sac_events := _events_of_type(events, "unit_sacrificed")
	assert_eq(sac_events.size(), 1)
	var payload: Dictionary = (sac_events[0] as Dictionary).get("payload", {})
	assert_true(bool(payload.get("token", false)), "unit_sacrificed event marks token true")
	assert_eq(str(payload.get("card_id", "")), WORKER_TOKEN_ID)
	assert_eq(_events_of_type(events, "ability_trigger_resolved").size(), 0, "condition must filter token sacrifice")
	assert_eq(int(p1["zones"]["deck"].size()), p1_deck_before, "no draw for token sacrifice under condition")
	var token_engine = _two_player_engine(_deck_of(sac_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(token_engine)
	var token_2 := TokenHelperScript.create_token(token_engine, 0, WORKER_TOKEN_ID)
	_spawn_watcher(token_engine, 0, "watcher_any", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	var token_p1: Dictionary = token_engine.state.get_player(0)
	var token_deck_before: int = token_p1["zones"]["deck"].size()
	_play_directive(token_engine, 0, "dir_sac", [{"instance_id": token_2}])
	assert_eq(int(token_p1["zones"]["deck"].size()), token_deck_before - 1, "unfiltered watcher draws")


func test_leader_sacrifice_returns_to_leader_zone_increases_tax_and_can_redeploy() -> void:
	var sac_dir := _directive_card(
		"dir_sac_leader", "industry", [{"op": "sacrifice", "target": {"scope": "friendly_leader"}}]
	)
	var leader_config := {
		"card_id": "test_leader",
		"name": "Test Leader",
		"kind": "leader",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
	}
	var engine = _create_engine(
		[
			_player("P1", "industry", _deck_of(sac_dir), {"leader_config": leader_config}),
			_player("P2", "military", _deck_of(_unit_card("mil_filler", "military"))),
		]
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["industry"]["capacity"] = 5
	p1["resources"]["industry"]["available"] = 5
	_require_ok(engine, 0, "deploy_leader", {"payment": {}})
	var leader_id := int(p1["leader"]["instance_id"])
	var leader_card: Dictionary = engine.state.card_instances[str(leader_id)]
	assert_true(p1["zones"]["battlefield"].has(leader_id), "leader deployed")
	var destroy_watcher := _spawn_watcher(
		engine, 0, "destroy_watcher", "leader_destroyed", [{"op": "draw_cards", "count": 1}]
	)
	var own_unit := _spawn_unit(engine, 0, "own_unit", 1, 1)
	var p1_hand_before: int = p1["zones"]["hand"].size()
	var bad_target := _action(
		engine,
		0,
		"play_directive",
		{
			"instance_id": _find_in_hand(engine, 0, "dir_sac_leader"),
			"payment": {},
			"targets": [{"instance_id": own_unit}],
		}
	)
	assert_false(bad_target.get("ok", true), "friendly_leader must reject non-leader target")
	assert_eq(str(bad_target.get("error", "")), "INVALID_TARGET")
	assert_true(p1["zones"]["battlefield"].has(own_unit), "rejected target does not sacrifice")
	var result := _play_directive(engine, 0, "dir_sac_leader", [{"instance_id": leader_id}])
	var events: Array = result.get("events", [])
	assert_false(p1["zones"]["battlefield"].has(leader_id), "leader leaves battlefield")
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "leader returns to leader zone")
	assert_eq(str(leader_card.get("zone", "")), "leader_zone")
	assert_eq(int(p1["leader"].get("tax_generic", 0)), 2, "Leader tax increases by 2 generic")
	var left := _event_of_type(events, "leader_left_battlefield")
	assert_eq(str((left.get("payload", {}) as Dictionary).get("reason", "")), "sacrificed")
	assert_eq(int((left.get("payload", {}) as Dictionary).get("new_tax_generic", 0)), 2)
	assert_eq(_events_of_type(events, "leader_destroyed").size(), 0, "sacrifice must not emit leader_destroyed trigger")
	assert_eq(_events_of_type(events, "unit_sacrificed").size(), 0, "leader is not emitted as unit_sacrificed")
	assert_eq(_events_of_type(events, "ability_trigger_resolved").size(), 0, "leader_destroyed watcher must not fire")
	assert_eq(int(p1["zones"]["hand"].size()), p1_hand_before - 1, "directive left hand and no trigger draw")
	assert_true(p1["zones"]["battlefield"].has(destroy_watcher), "watcher remains")
	var legal := LegalActionsScript.list_legal_actions(engine)
	var redeploy := {}
	for raw in legal:
		var action: Dictionary = raw
		if str(action.get("type", "")) == "deploy_leader" and int(action.get("actor", -1)) == 0:
			redeploy = action
			break
	assert_false(redeploy.is_empty(), "leader should be redeployable from leader zone")
	var payment: Dictionary = redeploy.get("payload", {}).get("payment", {})
	var total := 0
	for key in payment.keys():
		total += int(payment[key])
	assert_eq(total, 2, "redeploy payment includes +2 generic tax")
	_require_ok(engine, 0, "deploy_leader", {"payment": payment})
	assert_true(p1["zones"]["battlefield"].has(leader_id), "leader redeployed after tax")
	assert_eq(int(p1["leader"].get("tax_generic", 0)), 2, "tax persists after redeploy")


func test_leader_sacrifice_triggers_leader_sacrificed_and_permanent_sacrificed() -> void:
	var sac_dir := _directive_card(
		"dir_sac_leader", "industry", [{"op": "sacrifice", "target": {"scope": "friendly_leader"}}]
	)
	var leader_config := {
		"card_id": "test_leader",
		"name": "Test Leader",
		"kind": "leader",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
	}
	var watcher_ability := {
		"kind": "triggered",
		"name": "Sac Watcher",
		"trigger": "leader_sacrificed",
		"condition": "sacrificed_nontoken",
		"effects": [{"op": "draw_cards", "count": 1}],
	}
	var engine = _create_engine(
		[
			_player("P1", "industry", _deck_of(sac_dir), {"leader_config": leader_config}),
			_player("P2", "military", _deck_of(_unit_card("mil_filler", "military"))),
		]
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	_deploy_test_leader(engine, 0)
	var leader_id := int(p1["leader"]["instance_id"])
	_spawn_unit(engine, 0, "leader_watcher", 1, 3, [watcher_ability])
	var deck_before: int = p1["zones"]["deck"].size()
	var result := _play_directive(engine, 0, "dir_sac_leader", [{"instance_id": leader_id}])
	var events: Array = result.get("events", [])
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "leader returned to leader zone")
	assert_eq(int(p1["leader"]["tax_generic"]), 2)
	var resolved := _events_of_type(events, "ability_trigger_resolved")
	assert_eq(resolved.size(), 1, "leader_sacrificed trigger should resolve")
	var payload: Dictionary = (resolved[0] as Dictionary).get("payload", {})
	assert_eq(str(payload.get("trigger", "")), "leader_sacrificed")
	assert_eq(int(p1["zones"]["deck"].size()), deck_before - 1, "trigger effect resolved")


func test_sacrifice_friendly_infrastructure_scope_and_invalid_targets() -> void:
	var sac_dir := _directive_card(
		"dir_sac_infra", "industry", [{"op": "sacrifice", "target": {"scope": "friendly_infrastructure"}}]
	)
	var engine = _two_player_engine(_deck_of(sac_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var own_unit := _spawn_unit(engine, 0, "own_unit", 1, 1)
	var own_infra := _spawn_infrastructure(engine, 0, "own_infra")
	var opp_infra := _spawn_infrastructure(engine, 1, "opp_infra")
	var hand_id := _find_in_hand(engine, 0, "dir_sac_infra")
	var hash_before: String = engine.state.state_hash()
	for bad_id in [own_unit, opp_infra]:
		var rejected := _action(
			engine, 0, "play_directive", {"instance_id": hand_id, "payment": {}, "targets": [{"instance_id": bad_id}]}
		)
		assert_false(rejected.get("ok", true), "friendly_infrastructure should reject non-friendly-infra target")
		assert_eq(str(rejected.get("error", "")), "INVALID_TARGET")
		assert_eq(engine.state.state_hash(), hash_before, "rejected sacrifice must not mutate state")
	var result := _play_directive(engine, 0, "dir_sac_infra", [{"instance_id": own_infra}])
	var events: Array = result.get("events", [])
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_true(p1["zones"]["graveyard"].has(own_infra), "own infrastructure goes to graveyard")
	assert_false(p1["zones"]["battlefield"].has(own_infra))
	assert_true(p1["zones"]["battlefield"].has(own_unit), "unit untouched")
	assert_true(p2["zones"]["battlefield"].has(opp_infra), "opposing infrastructure untouched")
	var perm_events := _events_of_type(events, "permanent_sacrificed")
	assert_eq(perm_events.size(), 1, "infrastructure sacrifice emits permanent_sacrificed event")
	assert_eq(_events_of_type(events, "unit_sacrificed").size(), 0)
	var payload: Dictionary = (perm_events[0] as Dictionary).get("payload", {})
	assert_eq(str(payload.get("kind", "")), "infrastructure")
	assert_eq(str(payload.get("context", {}).get("source_kind", "")), "sacrifice")


func test_forced_opponent_sacrifice_uses_opponent_graveyard_and_triggers() -> void:
	var force_dir := _directive_card(
		"dir_force", "underworld", [{"op": "sacrifice", "target": {"scope": "opposing_unit"}}]
	)
	var engine = _two_player_engine(_deck_of(force_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_unit := _spawn_unit(engine, 0, "own_unit", 1, 1)
	var opp_victim := _spawn_unit(engine, 1, "opp_victim", 1, 1)
	_spawn_watcher(engine, 1, "opp_watcher", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	var p2_deck_before: int = p2["zones"]["deck"].size()
	var hand_id := _find_in_hand(engine, 0, "dir_force")
	var hash_before: String = engine.state.state_hash()
	var rejected := _action(
		engine, 0, "play_directive", {"instance_id": hand_id, "payment": {}, "targets": [{"instance_id": own_unit}]}
	)
	assert_false(rejected.get("ok", true), "opposing_unit should reject friendly target")
	assert_eq(str(rejected.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before)
	var result := _play_directive(engine, 0, "dir_force", [{"instance_id": opp_victim}])
	var events: Array = result.get("events", [])
	assert_true(p2["zones"]["graveyard"].has(opp_victim), "forced sacrifice goes to controller graveyard")
	assert_false(p1["zones"]["graveyard"].has(opp_victim), "forced sacrifice not in actor graveyard")
	assert_true(p1["zones"]["battlefield"].has(own_unit), "actor unit untouched")
	var sac_event := _event_of_type(events, "unit_sacrificed")
	assert_eq(int(sac_event.get("actor", -1)), 1, "event actor is the sacrificing controller")
	var payload: Dictionary = sac_event.get("payload", {})
	assert_eq(int(payload.get("controller_seat", -1)), 1)
	assert_eq(int(payload.get("owner_seat", -1)), 1)
	assert_eq(_events_of_type(events, "unit_destroyed").size(), 0)
	assert_eq(int(p2["zones"]["deck"].size()), p2_deck_before - 1, "opponent watcher trigger resolved")
	var resolved := _events_of_type(events, "ability_trigger_resolved")
	assert_eq(resolved.size(), 1)
	assert_eq(int((resolved[0] as Dictionary).get("actor", -1)), 1)


func test_any_permanent_and_friendly_permanent_scopes_and_operation_rejection() -> void:
	var force_dir := _directive_card(
		"dir_force_any", "underworld", [{"op": "sacrifice", "target": {"scope": "any_permanent"}}]
	)
	var engine = _two_player_engine(_deck_of(force_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_infra := _spawn_infrastructure(engine, 0, "own_infra")
	var opp_infra := _spawn_infrastructure(engine, 1, "opp_infra")
	var own_op := _place_operation(engine, 0, "turn_started", [{"op": "gain_life", "amount": 1}])
	var opp_op := _place_operation(engine, 1, "turn_started", [{"op": "gain_life", "amount": 1}])
	var valid_friendly := EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "sacrifice", "target": {"scope": "friendly_permanent"}}], [{"instance_id": own_infra}]
	)
	assert_true(valid_friendly.get("ok", false), "friendly_permanent accepts own permanent")
	var hash_before: String = engine.state.state_hash()
	var invalid_opposing := _apply_direct(
		engine, 0, {"op": "sacrifice", "target": {"scope": "friendly_permanent"}}, {"instance_id": opp_infra}
	)
	assert_false(invalid_opposing.get("ok", true), "friendly_permanent rejects opponent permanent")
	assert_eq(str(invalid_opposing.get("error", "")), "INVALID_TARGET")
	for op_id in [own_op, opp_op]:
		var invalid_op := _apply_direct(
			engine, 0, {"op": "sacrifice", "target": {"scope": "any_permanent"}}, {"instance_id": op_id}
		)
		assert_false(invalid_op.get("ok", true), "sacrifice must reject operation-zone card")
		assert_eq(str(invalid_op.get("error", "")), "INVALID_TARGET")
	var invalid_self := _apply_direct(
		engine,
		0,
		{"op": "sacrifice", "target": {"scope": "self"}},
		{"instance_id": own_op},
		{},
		{"source_instance_id": own_op}
	)
	assert_false(invalid_self.get("ok", true), "self sacrifice must reject non-permanent source")
	assert_eq(engine.state.state_hash(), hash_before, "invalid sacrifices must not mutate state")
	var result := _play_directive(engine, 0, "dir_force_any", [{"instance_id": opp_infra}])
	var events: Array = result.get("events", [])
	assert_true(p2["zones"]["graveyard"].has(opp_infra), "opponent permanent forced into its graveyard")
	assert_true(p1["zones"]["battlefield"].has(own_infra), "own infrastructure retained")
	var perm_event := _event_of_type(events, "permanent_sacrificed")
	assert_eq(str((perm_event.get("payload", {}) as Dictionary).get("kind", "")), "infrastructure")


func test_each_friendly_sacrifice_requires_target_and_resolves_snapshot() -> void:
	var each_dir := _directive_card(
		"dir_each_sac", "industry", [{"op": "sacrifice", "target": {"scope": "friendly_unit"}, "each": true}]
	)
	var engine = _two_player_engine(_deck_of(each_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var legal_before := LegalActionsScript.list_legal_actions(engine)
	var offered_without_targets := false
	for raw in legal_before:
		var action: Dictionary = raw
		if str(action.get("type", "")) == "play_directive":
			offered_without_targets = true
	assert_false(offered_without_targets, "each sacrifice directive with no legal targets must not be offered")
	var hand_id := _find_in_hand(engine, 0, "dir_each_sac")
	var hash_before: String = engine.state.state_hash()
	var rejected := _action(engine, 0, "play_directive", {"instance_id": hand_id, "payment": {}})
	assert_false(rejected.get("ok", true), "each sacrifice with no legal targets rejected")
	assert_eq(str(rejected.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before)
	var unit_a := _spawn_unit(engine, 0, "unit_a", 1, 1)
	var unit_b := _spawn_unit(engine, 0, "unit_b", 1, 1)
	var own_infra := _spawn_infrastructure(engine, 0, "own_infra")
	var opp_unit := _spawn_unit(engine, 1, "opp_unit", 1, 1)
	var legal_after := LegalActionsScript.list_legal_actions(engine)
	var offered := false
	for raw2 in legal_after:
		var action2: Dictionary = raw2
		if (
			str(action2.get("type", "")) == "play_directive"
			and int(action2.get("payload", {}).get("instance_id", -1)) == hand_id
		):
			offered = true
	assert_true(offered, "each sacrifice directive offered when targets exist")
	var result := _require_ok(engine, 0, "play_directive", {"instance_id": hand_id, "payment": {}})
	var events: Array = result.get("events", [])
	assert_true(p1["zones"]["graveyard"].has(unit_a), "first friendly unit sacrificed")
	assert_true(p1["zones"]["graveyard"].has(unit_b), "second friendly unit sacrificed")
	assert_false(p1["zones"]["battlefield"].has(unit_a))
	assert_false(p1["zones"]["battlefield"].has(unit_b))
	assert_true(p1["zones"]["battlefield"].has(own_infra), "infrastructure not matched by friendly_unit")
	assert_true(p2["zones"]["battlefield"].has(opp_unit), "opponent unit not matched")
	assert_eq(_events_of_type(events, "unit_sacrificed").size(), 2)
	assert_eq(_events_of_type(events, "unit_destroyed").size(), 0)


func test_each_opposing_sacrifice_forces_all_opponent_units() -> void:
	var each_dir := _directive_card(
		"dir_each_opp", "underworld", [{"op": "sacrifice", "target": {"scope": "opposing_unit"}, "each": true}]
	)
	var engine = _two_player_engine(_deck_of(each_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_unit := _spawn_unit(engine, 0, "own_unit", 1, 1)
	var opp_a := _spawn_unit(engine, 1, "opp_a", 1, 1)
	var opp_b := _spawn_unit(engine, 1, "opp_b", 1, 1)
	var opp_infra := _spawn_infrastructure(engine, 1, "opp_infra")
	var result := _play_directive(engine, 0, "dir_each_opp")
	var events: Array = result.get("events", [])
	assert_true(p2["zones"]["graveyard"].has(opp_a), "first opponent unit sacrificed")
	assert_true(p2["zones"]["graveyard"].has(opp_b), "second opponent unit sacrificed")
	assert_false(p2["zones"]["battlefield"].has(opp_a))
	assert_false(p2["zones"]["battlefield"].has(opp_b))
	assert_true(p2["zones"]["battlefield"].has(opp_infra), "opponent infrastructure untouched")
	assert_true(p1["zones"]["battlefield"].has(own_unit), "own unit untouched")
	var sac_events := _events_of_type(events, "unit_sacrificed")
	assert_eq(sac_events.size(), 2)
	for raw in sac_events:
		assert_eq(int((raw as Dictionary).get("actor", -1)), 1, "opponent is event actor")


func test_permanent_sacrificed_trigger_fires_for_units_and_infrastructure() -> void:
	var engine = _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	_spawn_watcher(
		engine, 0, "perm_watcher", "permanent_sacrificed", [{"op": "draw_cards", "count": 1}], "sacrificed_nontoken"
	)
	var unit_id := _spawn_unit(engine, 0, "own_unit", 1, 1)
	var deck_before: int = p1["zones"]["deck"].size()
	var unit_events: Array = []
	var unit_result := EffectExecutorScript.apply_effect(
		engine, 0, {"op": "sacrifice", "target": {"scope": "friendly_unit"}}, {}, unit_events, {"instance_id": unit_id}
	)
	assert_true(unit_result.get("ok", false), "unit sacrifice should succeed")
	assert_eq(int(p1["zones"]["deck"].size()), deck_before - 1, "permanent_sacrificed watcher drew for unit")
	assert_eq(_events_of_type(unit_events, "ability_trigger_resolved").size(), 1)
	assert_eq(_events_of_type(unit_events, "unit_destroyed").size(), 0)
	var infra_id := _spawn_infrastructure(engine, 0, "own_infra")
	var infra_events: Array = []
	var infra_result := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "sacrifice", "target": {"scope": "friendly_infrastructure"}},
		{},
		infra_events,
		{"instance_id": infra_id}
	)
	assert_true(infra_result.get("ok", false), "infrastructure sacrifice should succeed")
	assert_eq(int(p1["zones"]["deck"].size()), deck_before - 2, "permanent_sacrificed watcher drew for infrastructure")
	assert_eq(_events_of_type(infra_events, "ability_trigger_resolved").size(), 1)


func test_sacrifice_trigger_order_and_apnap_out_of_turn_operation() -> void:
	var sac_dir := _directive_card("dir_sac", "underworld", [{"op": "sacrifice", "target": {"scope": "friendly_unit"}}])
	var engine = _two_player_engine(_deck_of(sac_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var victim := _spawn_unit(engine, 0, "victim", 1, 1)
	_spawn_watcher(engine, 0, "watcher_a", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	_spawn_watcher(engine, 0, "watcher_b", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	var p1: Dictionary = engine.state.get_player(0)
	var deck_before: int = p1["zones"]["deck"].size()
	_play_directive(engine, 0, "dir_sac", [{"instance_id": victim}])
	assert_eq(str(engine.state.pending_decision.get("type", "")), "trigger_order", "two triggers require ordering")
	var triggers: Array = engine.state.pending_decision.get("triggers", [])
	assert_eq(triggers.size(), 2, "two order candidates")
	var chosen_index := int((triggers[0] as Dictionary).get("index", 0))
	_require_ok(engine, 0, "order_triggers", {"trigger_index": chosen_index})
	assert_true(engine.state.pending_decision.is_empty(), "all triggers resolved after ordering")
	assert_eq(int(p1["zones"]["deck"].size()), deck_before - 2, "both watcher triggers drew")
	assert_true(engine.state.pending_triggers.is_empty())
	var forced_dir := _directive_card(
		"dir_force", "underworld", [{"op": "sacrifice", "target": {"scope": "opposing_unit"}}]
	)
	var apnap_engine = _two_player_engine(_deck_of(forced_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(apnap_engine)
	var p2: Dictionary = apnap_engine.state.get_player(1)
	var opp_victim := _spawn_unit(apnap_engine, 1, "opp_victim", 1, 1)
	var op_id := _place_operation(apnap_engine, 1, "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	var p2_deck_before: int = p2["zones"]["deck"].size()
	var p2_hand_before: int = p2["zones"]["hand"].size()
	var forced := _play_directive(apnap_engine, 0, "dir_force", [{"instance_id": opp_victim}])
	var forced_events: Array = forced.get("events", [])
	assert_eq(_events_of_type(forced_events, "operation_resolved").size(), 1, "out-of-turn op resolved")
	assert_false(p2["zones"]["operation_zone"].has(op_id), "operation consumed")
	assert_true(p2["zones"]["graveyard"].has(op_id), "operation moved to graveyard")
	assert_eq(int(p2["zones"]["deck"].size()), p2_deck_before - 1, "opponent drew from trigger")
	assert_eq(int(p2["zones"]["hand"].size()), p2_hand_before + 1, "opponent hand gained drawn card")


func test_activated_ability_self_sacrifice_resolves_remaining_effects() -> void:
	var ability := {
		"kind": "activated",
		"name": "Last Stand",
		"timing": "development",
		"cost": {"generic": 0, "pips": {}},
		"once_per_turn": true,
		"effects":
		[
			{"op": "sacrifice", "target": {"scope": "self"}},
			{"op": "draw_cards", "count": 2},
		],
	}
	var engine = _two_player_engine(
		_deck_of(_unit_card("filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_start_to_development(engine)
	var self_unit := _spawn_unit(engine, 0, "self_sac", 2, 2, [ability])
	_spawn_watcher(engine, 0, "watcher", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = p1["zones"]["hand"].size()
	var deck_before: int = p1["zones"]["deck"].size()
	var legal := LegalActionsScript.list_legal_actions(engine)
	var activate := {}
	for raw in legal:
		var action: Dictionary = raw
		if (
			str(action.get("type", "")) == "activate_ability"
			and int(action.get("payload", {}).get("instance_id", -1)) == self_unit
		):
			activate = action
			break
	assert_false(activate.is_empty(), "self-sacrifice ability should be offered")
	var targets: Array = activate.get("payload", {}).get("targets", [])
	assert_eq(targets.size(), 2, "one target slot per effect")
	assert_eq(int((targets[0] as Dictionary).get("instance_id", -1)), self_unit)
	var result := _require_ok(engine, 0, "activate_ability", activate.get("payload", {}))
	var events: Array = result.get("events", [])
	assert_false(p1["zones"]["battlefield"].has(self_unit), "source sacrificed itself")
	assert_true(p1["zones"]["graveyard"].has(self_unit), "source in graveyard")
	assert_eq(int(p1["zones"]["hand"].size()), hand_before + 3, "ability drew 2 plus watcher drew 1")
	assert_eq(int(p1["zones"]["deck"].size()), deck_before - 3, "ability drew 2 plus watcher drew 1")
	var sac_event := _event_of_type(events, "unit_sacrificed")
	assert_eq(int((sac_event.get("payload", {}) as Dictionary).get("instance_id", -1)), self_unit)
	assert_eq(_events_of_type(events, "ability_trigger_resolved").size(), 1, "watcher fired for self-sacrifice")
	assert_eq(_events_of_type(events, "unit_destroyed").size(), 0)
	var legal_after := LegalActionsScript.list_legal_actions(engine)
	for raw2 in legal_after:
		var action2: Dictionary = raw2
		if str(action2.get("type", "")) == "activate_ability":
			assert_ne(int(action2.get("payload", {}).get("instance_id", -1)), self_unit, "removed source gone")


func test_activated_ability_sacrifice_other_respects_once_per_turn_and_targets() -> void:
	var ability := {
		"kind": "activated",
		"name": "Cull",
		"timing": "development",
		"cost": {"generic": 0, "pips": {}},
		"once_per_turn": true,
		"effects":
		[
			{"op": "sacrifice", "target": {"scope": "friendly_unit", "restrictions": ["other"]}},
			{"op": "draw_cards", "count": 1},
		],
	}
	var engine = _two_player_engine(
		_deck_of(_unit_card("filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_start_to_development(engine)
	var source := _spawn_unit(engine, 0, "culler", 2, 2, [ability])
	var victim := _spawn_unit(engine, 0, "victim", 1, 1)
	var opp_unit := _spawn_unit(engine, 1, "opp_unit", 1, 1)
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = p1["zones"]["hand"].size()
	var legal := LegalActionsScript.list_legal_actions(engine)
	var options: Array = []
	for raw in legal:
		var action: Dictionary = raw
		if (
			str(action.get("type", "")) == "activate_ability"
			and int(action.get("payload", {}).get("instance_id", -1)) == source
		):
			options.append(action)
	assert_eq(options.size(), 1, "only the other friendly unit is a legal target")
	var option: Dictionary = options[0]
	var targets: Array = option.get("payload", {}).get("targets", [])
	assert_eq(int((targets[0] as Dictionary).get("instance_id", -1)), victim)
	var hash_before: String = engine.state.state_hash()
	var invalid := _action(
		engine,
		0,
		"activate_ability",
		{
			"instance_id": source,
			"ability_index": 0,
			"payment": {},
			"targets": [{"instance_id": opp_unit}, {}],
		}
	)
	assert_false(invalid.get("ok", true), "opponent target rejected for friendly_unit")
	assert_eq(str(invalid.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before, "rejected activation must not mutate state")
	_require_ok(engine, 0, "activate_ability", option.get("payload", {}))
	assert_true(p1["zones"]["graveyard"].has(victim), "target sacrificed")
	assert_true(p1["zones"]["battlefield"].has(source), "source survives")
	assert_eq(int(p1["zones"]["hand"].size()), hand_before + 1, "draw resolved")
	var hash_after: String = engine.state.state_hash()
	var second := _action(
		engine,
		0,
		"activate_ability",
		{
			"instance_id": source,
			"ability_index": 0,
			"payment": {},
			"targets": [{"instance_id": source}, {}],
		}
	)
	assert_false(second.get("ok", true), "once per turn blocks second activation")
	assert_eq(str(second.get("error", "")), "ABILITY_ALREADY_USED")
	assert_eq(engine.state.state_hash(), hash_after, "rejected second activation must not mutate state")


func test_balance_metrics_count_sacrifice_events_distinct_from_destroyed() -> void:
	var fake_engine := {
		"state": GameStateScript.new(),
		"event_log":
		[
			{"type": "unit_sacrificed", "actor": 0, "payload": {"card_id": "u1", "token": false}},
			{"type": "permanent_sacrificed", "actor": 0, "payload": {"card_id": "i1"}},
			{"type": "leader_left_battlefield", "actor": 0, "payload": {"card_id": "l1", "reason": "sacrificed"}},
			{"type": "unit_destroyed", "actor": 1, "payload": {"card_id": "u2", "token": false}},
		],
	}
	var summary: Dictionary = BalanceMetricsScript.summarize(fake_engine)
	var counters: Dictionary = summary.get("counters", {})
	assert_eq(int(counters.get("units_sacrificed", 0)), 1)
	assert_eq(int(counters.get("permanents_sacrificed", 0)), 1)
	assert_eq(int(counters.get("leaders_sacrificed", 0)), 1)
	assert_eq(int(counters.get("leaders_left_battlefield", 0)), 1, "leader_left counts sacrificed leader")
	assert_eq(int(counters.get("units_destroyed", 0)), 1, "destroyed counter unaffected")
	assert_eq(int(counters.get("permanents_destroyed", 0)), 0)
	var card_stats: Dictionary = summary.get("card_stats_by_seat", {}).get("0", {})
	assert_eq(int(card_stats.get("u1", {}).get("sacrificed", 0)), 1)
	assert_eq(int(card_stats.get("u1", {}).get("destroyed", 0)), 0)
	assert_eq(int(card_stats.get("i1", {}).get("sacrificed", 0)), 1)
	assert_eq(int(card_stats.get("l1", {}).get("sacrificed", 0)), 1)
	assert_eq(int(card_stats.get("l1", {}).get("destroyed", 0)), 0)
	var seat1_stats: Dictionary = summary.get("card_stats_by_seat", {}).get("1", {})
	assert_eq(int(seat1_stats.get("u2", {}).get("destroyed", 0)), 1)


func _run_sacrifice_script() -> GameEngine:
	var sac_dir := _directive_card("dir_sac", "industry", [{"op": "sacrifice", "target": {"scope": "friendly_unit"}}])
	var engine = _two_player_engine(_deck_of(sac_dir), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var victim := _spawn_unit(engine, 0, "victim", 1, 1)
	_spawn_watcher(engine, 0, "watcher", "unit_sacrificed", [{"op": "draw_cards", "count": 1}])
	_play_directive(engine, 0, "dir_sac", [{"instance_id": victim}])
	_require_ok(engine, 0, "end_phase", {})
	return engine


func test_sacrifice_is_deterministic_and_serializes() -> void:
	var a := _run_sacrifice_script()
	var b := _run_sacrifice_script()
	assert_eq(a.state.state_hash(), b.state.state_hash(), "two sacrifice runs should hash identically")
	assert_eq(
		JSON.stringify(GameStateScript.canonicalize(a.serialize())),
		JSON.stringify(GameStateScript.canonicalize(b.serialize())),
		"two sacrifice serializations should match"
	)
	var restored = GameEngineScript.deserialize(a.serialize())
	assert_eq(restored.state.state_hash(), a.state.state_hash(), "deserialized sacrifice state hash matches")
	var cloned: GameStateScript = a.state.clone()
	assert_eq(cloned.state_hash(), a.state.state_hash(), "cloned sacrifice state hash matches")
	var p1: Dictionary = a.state.get_player(0)
	assert_eq(p1["zones"]["graveyard"].size(), 2, "victim and played directive in graveyard")
	assert_eq(int(a.state.phase), int(b.state.phase))
