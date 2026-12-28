extends "res://tests/framework/test_case.gd"
## Deterministic regression coverage for core mechanics:
## tokens, Shield, Debt, Pin, Graveyard unit recovery, PlayerView exposure,
## and scenario probe metric coverage.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const EffectExecutorScript = preload("res://src/core/effect_executor.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func _token_defs() -> Dictionary:
	return (
		ContentRuntimeScript
		. token_defs_to_runtime(
			[
				{
					"id": "test_worker_token",
					"name": "Test Worker",
					"factions": ["industry"],
					"power": 2,
					"toughness": 3,
					"abilities": [],
				},
				{
					"id": "test_recruit_token",
					"name": "Test Recruit",
					"factions": ["military"],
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


func _deck_of(card: Dictionary, count: int = 8) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(card.duplicate(true))
	return deck


func _player(player_name: String, faction: String, deck: Array, team: String = "") -> Dictionary:
	var player := {
		"name": player_name,
		"primary_faction": faction,
		"deck_config": deck,
	}
	if team != "":
		player["team"] = team
	return player


func _create_engine(players: Array, seed_value: int = 1234) -> GameEngine:
	var config := {
		"match_id": "core_mechanics",
		"seed": seed_value,
		"first_player_seat": 0,
		"token_defs": _token_defs(),
		"players": players,
	}
	var engine = GameEngineScript.create_match(config)
	assert_eq(engine.state.phase, GameStateScript.Phase.SETUP, "match config should be accepted")
	assert_eq(engine.state.players.size(), players.size(), "all seats should be created")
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


func _find_in_hand(engine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


func _play_directive(engine, seat: int, card_id: String, targets: Array = []) -> Dictionary:
	var instance_id := _find_in_hand(engine, seat, card_id)
	assert_true(instance_id >= 0, "%s should be in seat %d hand" % [card_id, seat])
	var payload := {"instance_id": instance_id, "payment": {}}
	if not targets.is_empty():
		payload["targets"] = targets
	return _require_ok(engine, seat, "play_directive", payload)


func _spawn_unit(engine, seat: int, card_id: String, power: int = 1, toughness: int = 1) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}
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


func _spawn_graveyard_card(engine, seat: int, card_id: String, kind: String) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": kind,
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"abilities": [],
	}
	if kind == "unit":
		config["power"] = 2
		config["toughness"] = 2
	var instance_id: int = engine._create_card_instance(seat, config, "graveyard")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["graveyard"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "graveyard"
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return instance_id


func _events_since(engine, baseline: int) -> Array:
	var out: Array = []
	for i in range(baseline, engine.event_log.size()):
		out.append(engine.event_log[i])
	return out


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _event_of_type(events: Array, event_type: String) -> Dictionary:
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			return raw
	return {}


func _event_index(events: Array, event_type: String) -> int:
	for i in range(events.size()):
		var event: Dictionary = events[i]
		if str(event.get("type", "")) == event_type:
			return i
	return -1


func test_create_token_effect_and_helper_apply_definition_stats() -> void:
	var create_dir := _directive_card(
		"dir_create_tokens", "industry", [{"op": "create_token", "token": "test_worker_token", "count": 2}]
	)
	var engine := _two_player_engine(
		_deck_of(create_dir), _deck_of(_unit_card("mil_filler", "military")), "industry", "military"
	)
	_start_to_development(engine)
	var hand_before: int = engine.state.get_player(0)["zones"]["hand"].size()
	var result := _play_directive(engine, 0, "dir_create_tokens")
	var events: Array = result.get("events", [])
	var created_events := _events_of_type(events, "token_created")
	assert_eq(created_events.size(), 1, "create_token batch should emit one token_created event")
	var payload: Dictionary = (created_events[0] as Dictionary).get("payload", {})
	assert_eq(str(payload.get("token", "")), "test_worker_token")
	assert_eq(int(payload.get("count", 0)), 2)
	var ids: Array = payload.get("instance_ids", [])
	assert_eq(ids.size(), 2, "two token instance ids should be reported")
	var p1: Dictionary = engine.state.get_player(0)
	var battlefield: Array = p1["zones"]["battlefield"]
	assert_eq(battlefield.size(), 2, "tokens should enter battlefield")
	assert_eq(p1["zones"]["hand"].size(), hand_before - 1, "directive left hand")
	for raw_id in ids:
		var instance_id := int(raw_id)
		assert_true(battlefield.has(instance_id), "token should be in battlefield zone")
		var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
		assert_false(card.is_empty(), "token should have a card instance")
		assert_eq(str(card.get("card_id", "")), "test_worker_token")
		assert_eq(str(card.get("kind", "")), "unit")
		assert_eq(str(card.get("zone", "")), "battlefield")
		assert_true(bool(card.get("face_up", false)), "token enters face up")
		assert_true(bool(card.get("ready", false)), "token enters ready")
		assert_true(bool(card.get("summoning_sick", false)), "token enters summoning sick")
		assert_true(bool(card.get("is_token", false)), "token is marked as a token")
		assert_eq(int(card.get("damage", -1)), 0)
		assert_eq(int(card.get("power", -1)), 2, "definition power applied")
		assert_eq(int(card.get("toughness", -1)), 3, "definition toughness applied")
	assert_ne(int(ids[0]), int(ids[1]), "each token gets a distinct instance id")
	var helper_engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_require_ok(helper_engine, 0, "start_match", {})
	var instances_before: int = helper_engine.state.card_instances.size()
	var next_instance_before := int(helper_engine.state.next_instance_id)
	var bad_id := TokenHelperScript.create_token(helper_engine, 0, "missing_token")
	assert_eq(bad_id, -1, "unknown token id should return -1")
	assert_eq(helper_engine.state.card_instances.size(), instances_before, "unknown token must not create an instance")
	assert_eq(int(helper_engine.state.next_instance_id), next_instance_before, "unknown token must not consume an id")
	var good_id := TokenHelperScript.create_token(helper_engine, 0, "test_worker_token")
	assert_true(good_id > 0, "known token should create an instance")
	var helper_p1: Dictionary = helper_engine.state.get_player(0)
	assert_true(helper_p1["zones"]["battlefield"].has(good_id), "token should enter the battlefield")
	var helper_card: Dictionary = helper_engine.state.card_instances.get(str(good_id), {})
	assert_true(bool(helper_card.get("is_token", false)), "helper marks the instance as a token")
	assert_eq(str(helper_card.get("card_id", "")), "test_worker_token")


func test_token_leaving_play_is_erased_while_normal_units_move_to_zone() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_require_ok(engine, 0, "start_match", {})
	var token_id := TokenHelperScript.create_token(engine, 0, "test_worker_token")
	var unit_id := _spawn_unit(engine, 0, "normal_unit", 1, 1)
	var p1: Dictionary = engine.state.get_player(0)
	var token_events: Array = []
	var token_result := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_unit"}},
		{},
		token_events,
		{"instance_id": token_id}
	)
	assert_true(token_result.get("ok", false), "destroying token should succeed: %s" % str(token_result))
	assert_false(p1["zones"]["battlefield"].has(token_id), "token should leave battlefield")
	assert_false(p1["zones"]["graveyard"].has(token_id), "token must not enter graveyard")
	assert_false(engine.state.card_instances.has(str(token_id)), "token card instance should be erased")
	var token_destroyed := _event_of_type(token_events, "unit_destroyed")
	var token_payload: Dictionary = token_destroyed.get("payload", {})
	assert_eq(str(token_payload.get("card_id", "")), "test_worker_token")
	assert_true(bool(token_payload.get("token", false)), "unit_destroyed event marks token")
	var unit_events: Array = []
	var unit_result := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_unit"}},
		{},
		unit_events,
		{"instance_id": unit_id}
	)
	assert_true(unit_result.get("ok", false), "destroying normal unit should succeed: %s" % str(unit_result))
	assert_false(p1["zones"]["battlefield"].has(unit_id))
	assert_true(p1["zones"]["graveyard"].has(unit_id), "normal unit should enter graveyard")
	assert_true(engine.state.card_instances.has(str(unit_id)), "normal unit instance should remain")
	var unit_card: Dictionary = engine.state.card_instances[str(unit_id)]
	assert_eq(str(unit_card.get("zone", "")), "graveyard")
	assert_false(bool(unit_card.get("is_token", false)))
	var unit_destroyed := _event_of_type(unit_events, "unit_destroyed")
	var unit_payload: Dictionary = unit_destroyed.get("payload", {})
	assert_false(bool(unit_payload.get("token", true)), "unit_destroyed event marks non-token")
	var bounce_token_id := TokenHelperScript.create_token(engine, 0, "test_worker_token")
	var bounce_unit_id := _spawn_unit(engine, 0, "bounce_unit", 1, 1)
	var hand_before: int = p1["zones"]["hand"].size()
	var bounce_events: Array = []
	var bounce_result := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "return_to_hand", "target": {"scope": "any_unit"}},
		{},
		bounce_events,
		{"instance_id": bounce_token_id}
	)
	assert_true(bounce_result.get("ok", false), "returning token should succeed: %s" % str(bounce_result))
	assert_false(p1["zones"]["battlefield"].has(bounce_token_id), "token should leave battlefield")
	assert_false(p1["zones"]["hand"].has(bounce_token_id), "token must not enter hand")
	assert_false(p1["zones"]["graveyard"].has(bounce_token_id), "token must not enter graveyard")
	assert_false(engine.state.card_instances.has(str(bounce_token_id)), "token instance should be erased")
	assert_eq(p1["zones"]["hand"].size(), hand_before, "hand size unchanged by token bounce")
	var removed := _event_of_type(bounce_events, "token_removed")
	var removed_payload: Dictionary = removed.get("payload", {})
	assert_eq(int(removed_payload.get("target_instance_id", -1)), bounce_token_id)
	assert_eq(str(removed_payload.get("card_id", "")), "test_worker_token")
	assert_true(
		_event_of_type(bounce_events, "permanent_returned_to_hand").is_empty(),
		"token bounce must not emit the normal return event"
	)
	var return_events: Array = []
	var return_result := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "return_to_hand", "target": {"scope": "any_unit"}},
		{},
		return_events,
		{"instance_id": bounce_unit_id}
	)
	assert_true(return_result.get("ok", false), "returning normal unit should succeed: %s" % str(return_result))
	assert_true(p1["zones"]["hand"].has(bounce_unit_id), "normal unit should enter hand")
	assert_false(p1["zones"]["battlefield"].has(bounce_unit_id))
	assert_eq(p1["zones"]["hand"].size(), hand_before + 1)
	var bounce_card: Dictionary = engine.state.card_instances[str(bounce_unit_id)]
	assert_eq(str(bounce_card.get("zone", "")), "hand")
	assert_false(bool(bounce_card.get("face_up", true)))
	assert_false(bool(bounce_card.get("ready", true)))
	assert_false(bool(bounce_card.get("committed", true)))
	assert_false(bool(bounce_card.get("summoning_sick", true)))
	assert_eq(int(bounce_card.get("damage", -1)), 0)


func test_gain_shield_stacks_and_persists_across_turns() -> void:
	var shield_dir := _directive_card("dir_shield", "government", [{"op": "gain_shield", "amount": 2}])
	var engine := _two_player_engine(
		_deck_of(shield_dir), _deck_of(_unit_card("mil_filler", "military")), "government", "military"
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(int(p1.get("shield", -1)), 0, "players start with zero shield")
	var first := _play_directive(engine, 0, "dir_shield")
	assert_eq(int(p1.get("shield", 0)), 2)
	var first_events := _events_of_type(first.get("events", []), "shield_gained")
	assert_eq(first_events.size(), 1)
	var first_payload: Dictionary = (first_events[0] as Dictionary).get("payload", {})
	assert_eq(int(first_payload.get("amount", 0)), 2)
	assert_eq(int(first_payload.get("shield", 0)), 2)
	var second := _play_directive(engine, 0, "dir_shield")
	assert_eq(int(p1.get("shield", 0)), 4, "shield stacks")
	assert_eq(int(engine.state.get_player(1).get("shield", -1)), 0, "opponent shield unaffected")
	var second_events := _events_of_type(second.get("events", []), "shield_gained")
	var second_payload: Dictionary = (second_events[0] as Dictionary).get("payload", {})
	assert_eq(int(second_payload.get("shield", 0)), 4)
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(p1.get("shield", 0)), 4, "shield persists through opponent turn")
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(p1.get("shield", 0)), 4, "shield persists into controller's next turn")
	var life_before := int(p1.get("life", 0))
	var lose_events: Array = []
	var lose_result := EffectExecutorScript.apply_effect(
		engine, 0, {"op": "lose_life", "amount": 2}, {}, lose_events, {}
	)
	assert_true(lose_result.get("ok", false), "lose_life should succeed")
	assert_eq(int(p1.get("life", 0)), life_before - 2, "lose_life reduces life")
	assert_eq(int(p1.get("shield", 0)), 4, "lose_life bypasses Shield")


func test_player_effect_damage_absorbs_shield_before_life_and_emits_events() -> void:
	var shield_dir := _directive_card("dir_shield", "government", [{"op": "gain_shield", "amount": 3}])
	var burn_dir := _directive_card(
		"dir_burn", "military", [{"op": "deal_damage_to_player", "amount": 2, "target": {"scope": "any_opponent"}}]
	)
	var engine := _two_player_engine(_deck_of(shield_dir), _deck_of(burn_dir), "government", "military")
	_start_to_development(engine)
	_play_directive(engine, 0, "dir_shield")
	assert_eq(int(engine.state.get_player(0)["shield"]), 3)
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	_advance_to_phase(engine, 1, GameStateScript.Phase.DEVELOPMENT)
	var p1: Dictionary = engine.state.get_player(0)
	var first := _play_directive(engine, 1, "dir_burn", [{"seat": 0}])
	assert_eq(int(p1["life"]), 30, "shield absorbs all 2 damage")
	assert_eq(int(p1["shield"]), 1, "shield reduced by absorbed damage")
	var first_events: Array = first.get("events", [])
	var absorbed := _event_of_type(first_events, "ward_absorbed")
	var absorbed_payload: Dictionary = absorbed.get("payload", {})
	assert_eq(int(absorbed_payload.get("target_seat", -1)), 0)
	assert_eq(int(absorbed_payload.get("amount", 0)), 2)
	assert_eq(int(absorbed_payload.get("shield_after", -1)), 1)
	var damage_event := _event_of_type(first_events, "damage_dealt")
	var damage_payload: Dictionary = damage_event.get("payload", {})
	assert_eq(int(damage_payload.get("target_seat", -1)), 0)
	assert_eq(int(damage_payload.get("amount", 0)), 2)
	assert_eq(int(damage_payload.get("life_before", -1)), 30)
	assert_eq(int(damage_payload.get("life_after", -1)), 30)
	assert_eq(int(damage_payload.get("shield_absorbed", -1)), 2)
	assert_eq(int(damage_payload.get("damage_dealt", -1)), 0)
	var absorbed_index := _event_index(first_events, "ward_absorbed")
	var damage_index := _event_index(first_events, "damage_dealt")
	assert_true(absorbed_index >= 0 and absorbed_index < damage_index, "ward_absorbed precedes damage event")
	var second := _play_directive(engine, 1, "dir_burn", [{"seat": 0}])
	assert_eq(int(p1["life"]), 29, "unabsorbed damage hits life")
	assert_eq(int(p1["shield"]), 0, "shield fully consumed")
	var second_events: Array = second.get("events", [])
	var second_absorbed := _event_of_type(second_events, "ward_absorbed")
	var second_absorbed_payload: Dictionary = second_absorbed.get("payload", {})
	assert_eq(int(second_absorbed_payload.get("amount", 0)), 1)
	assert_eq(int(second_absorbed_payload.get("shield_after", -1)), 0)
	var second_damage := _event_of_type(second_events, "damage_dealt")
	var second_damage_payload: Dictionary = second_damage.get("payload", {})
	assert_eq(int(second_damage_payload.get("amount", 0)), 2)
	assert_eq(int(second_damage_payload.get("life_before", -1)), 30)
	assert_eq(int(second_damage_payload.get("life_after", -1)), 29)
	assert_eq(int(second_damage_payload.get("shield_absorbed", -1)), 1)
	assert_eq(int(second_damage_payload.get("damage_dealt", -1)), 1)


func test_combat_damage_to_player_absorbs_shield_and_emits_events() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_require_ok(engine, 0, "start_match", {})
	var p2: Dictionary = engine.state.get_player(1)
	p2["shield"] = 2
	var attacker_id := _spawn_unit(engine, 0, "attacker", 3, 3)
	_advance_to_phase(engine, 0, GameStateScript.Phase.COMBAT)
	_require_ok(engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker_id, "target_seat": 1}]})
	_require_ok(engine, 1, "skip_blocks", {})
	var resolve := _require_ok(engine, 0, "resolve_combat", {})
	assert_eq(int(p2["life"]), 29, "1 damage penetrates 2 shield from 3 power")
	assert_eq(int(p2["shield"]), 0)
	var events: Array = resolve.get("events", [])
	var absorbed := _event_of_type(events, "ward_absorbed")
	var absorbed_payload: Dictionary = absorbed.get("payload", {})
	assert_eq(int(absorbed_payload.get("target_seat", -1)), 1)
	assert_eq(int(absorbed_payload.get("amount", 0)), 2)
	assert_eq(int(absorbed_payload.get("shield_after", -1)), 0)
	var combat_event := _event_of_type(events, "damage_dealt")
	var combat_payload: Dictionary = combat_event.get("payload", {})
	assert_eq(int(combat_payload.get("attacker_instance_id", -1)), attacker_id)
	assert_eq(int(combat_payload.get("target_seat", -1)), 1)
	assert_eq(int(combat_payload.get("damage", 0)), 3)
	assert_eq(int(combat_payload.get("shield_absorbed", -1)), 2)
	assert_eq(int(combat_payload.get("damage_dealt", -1)), 1)
	assert_eq(int(combat_payload.get("life_before", -1)), 30)
	assert_eq(int(combat_payload.get("life_after", -1)), 29)
	var absorbed_index := _event_index(events, "ward_absorbed")
	var combat_index := _event_index(events, "damage_dealt")
	assert_true(absorbed_index >= 0 and absorbed_index < combat_index, "ward_absorbed precedes combat event")


func test_shield_does_not_absorb_damage_dealt_to_units() -> void:
	var burn_dir := _directive_card(
		"dir_unit_burn", "industry", [{"op": "deal_damage", "amount": 2, "target": {"scope": "any_unit"}}]
	)
	var engine := _two_player_engine(
		_deck_of(burn_dir), _deck_of(_unit_card("mil_filler", "military")), "industry", "military"
	)
	_start_to_development(engine)
	var p2: Dictionary = engine.state.get_player(1)
	p2["shield"] = 3
	var unit_id := _spawn_unit(engine, 1, "mil_target", 1, 3)
	var play := _play_directive(engine, 0, "dir_unit_burn", [{"instance_id": unit_id}])
	var unit_card: Dictionary = engine.state.card_instances[str(unit_id)]
	assert_eq(int(unit_card.get("damage", -1)), 2, "unit takes marked damage")
	assert_eq(int(p2.get("shield", -1)), 3, "shield must not absorb unit damage")
	assert_eq(int(p2.get("life", -1)), 30, "unit damage must not hit player life")
	assert_true(p2["zones"]["battlefield"].has(unit_id), "unit survives nonlethal damage")
	var events: Array = play.get("events", [])
	assert_true(_event_of_type(events, "ward_absorbed").is_empty(), "no shield event for unit damage")
	var damage_events := _events_of_type(events, "damage_dealt")
	assert_eq(damage_events.size(), 1)
	assert_eq(str(damage_events[0].get("payload", {}).get("context", {}).get("target_kind", "")), "card")


func test_add_debt_targets_opponent_and_rejects_invalid_targets() -> void:
	var debt_dir := _directive_card(
		"dir_debt", "commerce", [{"op": "add_debt", "amount": 2, "target": {"scope": "any_opponent"}}]
	)
	var engine := _two_player_engine(
		_deck_of(debt_dir), _deck_of(_unit_card("mil_filler", "military")), "commerce", "military"
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p1.get("debt", -1)), 0, "players start with zero debt")
	assert_eq(int(p2.get("debt", -1)), 0)
	var hand_id := _find_in_hand(engine, 0, "dir_debt")
	assert_true(hand_id >= 0)
	var hash_before := engine.state.state_hash()
	var invalid := _action(
		engine, 0, "play_directive", {"instance_id": hand_id, "payment": {}, "targets": [{"seat": 0}]}
	)
	assert_false(invalid.get("ok", true), "self-target debt should be rejected")
	assert_eq(str(invalid.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before, "rejected debt target must not mutate state")
	var first := _play_directive(engine, 0, "dir_debt", [{"seat": 1}])
	assert_eq(int(p1.get("debt", -1)), 0, "actor does not gain debt")
	assert_eq(int(p2.get("debt", 0)), 2)
	var events: Array = first.get("events", [])
	var added := _event_of_type(events, "debt_added")
	var payload: Dictionary = added.get("payload", {})
	assert_eq(int(payload.get("target_seat", -1)), 1)
	assert_eq(int(payload.get("amount", 0)), 2)
	assert_eq(int(payload.get("debt", 0)), 2)
	_play_directive(engine, 0, "dir_debt", [{"seat": 1}])
	assert_eq(int(p2.get("debt", 0)), 4, "debt accumulates")


func test_add_debt_with_each_applies_to_opponents_and_excludes_teammates() -> void:
	var debt_dir := _directive_card(
		"dir_debt_each",
		"commerce",
		[{"op": "add_debt", "amount": 1, "target": {"scope": "any_opponent"}, "each": true}]
	)
	var players: Array = [
		_player("P1", "commerce", _deck_of(debt_dir)),
		_player("P2", "military", _deck_of(_unit_card("mil_filler", "military"))),
		_player("P3", "industry", _deck_of(_unit_card("ind_filler", "industry"))),
	]
	var engine := _create_engine(players)
	_start_to_development(engine)
	var first := _play_directive(engine, 0, "dir_debt_each")
	for seat in range(3):
		var expected := 0 if seat == 0 else 1
		assert_eq(int(engine.state.get_player(seat).get("debt", -1)), expected, "seat %d debt" % seat)
	var added := _events_of_type(first.get("events", []), "debt_added")
	assert_eq(added.size(), 2, "one debt event per opponent")
	var seats: Array = []
	for raw in added:
		var entry: Dictionary = raw
		var payload: Dictionary = entry.get("payload", {})
		seats.append(int(payload.get("target_seat", -1)))
	seats.sort()
	assert_eq(seats, [1, 2])
	var team_players: Array = [
		_player("A1", "commerce", _deck_of(debt_dir), "red"),
		_player("B1", "military", _deck_of(_unit_card("mil_filler", "military")), "blue"),
		_player("A2", "industry", _deck_of(_unit_card("ind_filler", "industry")), "red"),
		_player("B2", "government", _deck_of(_unit_card("gov_filler", "government")), "blue"),
	]
	var team_engine := _create_engine(team_players)
	_start_to_development(team_engine)
	_play_directive(team_engine, 0, "dir_debt_each")
	assert_eq(int(team_engine.state.get_player(0)["debt"]), 0, "actor gains no debt")
	assert_eq(int(team_engine.state.get_player(1)["debt"]), 1, "opponent gains debt")
	assert_eq(int(team_engine.state.get_player(2)["debt"]), 0, "teammate is not an opponent")
	assert_eq(int(team_engine.state.get_player(3)["debt"]), 1, "opponent gains debt")


func test_start_of_turn_debt_collection_reduces_primary_resources_and_resets_debt() -> void:
	var debt_dir := _directive_card(
		"dir_debt", "commerce", [{"op": "add_debt", "amount": 2, "target": {"scope": "any_opponent"}}]
	)
	var engine := _two_player_engine(
		_deck_of(debt_dir), _deck_of(_unit_card("mil_filler", "military")), "commerce", "military"
	)
	_start_to_development(engine)
	_play_directive(engine, 0, "dir_debt", [{"seat": 1}])
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p2["debt"]), 2)
	p2["resources"]["military"]["capacity"] = 5
	p2["resources"]["military"]["available"] = 0
	p2["resources"]["commerce"]["capacity"] = 4
	p2["resources"]["commerce"]["available"] = 4
	var baseline: int = engine.event_log.size()
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	p2 = engine.state.get_player(1)
	assert_eq(int(p2["debt"]), 0, "debt resets after collection")
	assert_eq(int(p2["resources"]["military"]["capacity"]), 5, "capacity is unchanged")
	assert_eq(int(p2["resources"]["military"]["available"]), 3, "primary available reduced by debt")
	assert_eq(int(p2["resources"]["commerce"]["available"]), 4, "non-primary resources untouched")
	assert_eq(int(p2["life"]), 30, "debt collection does not damage life")
	var collected := _events_of_type(_events_since(engine, baseline), "debt_paid")
	assert_eq(collected.size(), 1, "legacy debt collection emits one canonical debt_paid event")
	var payload: Dictionary = (collected[0] as Dictionary).get("payload", {})
	assert_eq(int(payload.get("amount", -1)), 2, "event reports paid amount")
	assert_eq(int(payload.get("paid", -1)), 2)
	assert_eq(int(payload.get("unpaid", -1)), 0)
	assert_eq(str(payload.get("faction", "")), "military")


func test_start_of_turn_debt_collection_handles_insufficient_resources() -> void:
	var debt_dir := _directive_card(
		"dir_debt", "commerce", [{"op": "add_debt", "amount": 3, "target": {"scope": "any_opponent"}}]
	)
	var engine := _two_player_engine(
		_deck_of(debt_dir), _deck_of(_unit_card("mil_filler", "military")), "commerce", "military"
	)
	_start_to_development(engine)
	_play_directive(engine, 0, "dir_debt", [{"seat": 1}])
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(int(p2["debt"]), 3)
	p2["resources"]["military"]["capacity"] = 1
	p2["resources"]["military"]["available"] = 0
	p2["resources"]["commerce"]["capacity"] = 4
	p2["resources"]["commerce"]["available"] = 4
	var baseline: int = engine.event_log.size()
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	p2 = engine.state.get_player(1)
	assert_eq(int(p2["debt"]), 0, "debt resets even when partially paid")
	assert_eq(int(p2["resources"]["military"]["capacity"]), 1)
	assert_eq(int(p2["resources"]["military"]["available"]), 0, "all available primary resources paid")
	assert_eq(int(p2["resources"]["commerce"]["available"]), 4, "non-primary resources untouched")
	assert_eq(int(p2["life"]), 30, "unpaid debt does not damage life")
	var rest := _events_since(engine, baseline)
	var paid: Array = _events_of_type(rest, "debt_paid")
	var unpaid: Array = _events_of_type(rest, "debt_unpaid")
	assert_eq([paid.size(), unpaid.size()], [1, 1])
	var payload: Dictionary = (paid[0] as Dictionary).get("payload", {})
	assert_eq([payload.get("paid"), payload.get("unpaid"), payload.get("faction")], [1, 2, "military"])
	assert_eq(int((unpaid[0] as Dictionary).get("payload", {}).get("amount", -1)), 2)


func test_pin_unit_marks_opponent_unit_and_rejects_friendly_target() -> void:
	var pin_dir := _directive_card("dir_pin", "military", [{"op": "pin_unit", "target": {"scope": "opposing_unit"}}])
	var engine := _two_player_engine(
		_deck_of(pin_dir), _deck_of(_unit_card("ind_filler", "industry")), "military", "industry"
	)
	_start_to_development(engine)
	var own_unit := _spawn_unit(engine, 0, "own_unit", 2, 2)
	var enemy_unit := _spawn_unit(engine, 1, "enemy_unit", 2, 2)
	var hand_id := _find_in_hand(engine, 0, "dir_pin")
	assert_true(hand_id >= 0)
	var hash_before := engine.state.state_hash()
	var invalid := _action(
		engine, 0, "play_directive", {"instance_id": hand_id, "payment": {}, "targets": [{"instance_id": own_unit}]}
	)
	assert_false(invalid.get("ok", true), "friendly unit must not be pinned by opposing_unit scope")
	assert_eq(str(invalid.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before, "rejected pin must not mutate state")
	var play := _play_directive(engine, 0, "dir_pin", [{"instance_id": enemy_unit}])
	var own_card: Dictionary = engine.state.card_instances[str(own_unit)]
	var enemy_card: Dictionary = engine.state.card_instances[str(enemy_unit)]
	assert_false(bool(own_card.get("pinned", false)), "own unit not pinned")
	assert_true(bool(enemy_card.get("pinned", false)), "opponent unit pinned")
	var pinned_event := _event_of_type(play.get("events", []), "status_added")
	var payload: Dictionary = pinned_event.get("payload", {})
	assert_eq(str(payload.get("status_id", "")), "pinned")
	assert_eq(int(payload.get("target_instance_id", -1)), enemy_unit)
	assert_eq(str(payload.get("card_id", "")), "enemy_unit")
	assert_true(_events_of_type(play.get("events", []), "unit_pinned").is_empty(), "legacy alias absent")


func test_pinned_unit_cannot_attack_and_is_excluded_from_legal_attackers() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("mil_filler", "military")),
		_deck_of(_unit_card("ind_filler", "industry")),
		"military",
		"industry"
	)
	_require_ok(engine, 0, "start_match", {})
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	_advance_to_phase(engine, 1, GameStateScript.Phase.DEVELOPMENT)
	var pinned_unit := _spawn_unit(engine, 1, "pinned_unit", 2, 2)
	var ready_unit := _spawn_unit(engine, 1, "ready_unit", 2, 2)
	engine.state.card_instances[str(pinned_unit)]["pinned"] = true
	_advance_to_phase(engine, 1, GameStateScript.Phase.COMBAT)
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)
	var hash_before := engine.state.state_hash()
	var rejected := _action(
		engine, 1, "declare_attackers", {"attackers": [{"instance_id": pinned_unit, "target_seat": 0}]}
	)
	assert_false(rejected.get("ok", true), "pinned attacker must be rejected")
	assert_eq(str(rejected.get("error", "")), "INVALID_ATTACKER")
	assert_eq(engine.state.state_hash(), hash_before, "rejected attack must not mutate state")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var pinned_listed := false
	var ready_listed := false
	for raw in legal:
		var action: Dictionary = raw
		if str(action.get("type", "")) != "declare_attackers":
			continue
		var payload: Dictionary = action.get("payload", {})
		for raw_entry in payload.get("attackers", []):
			var entry: Dictionary = raw_entry
			var instance_id := int(entry.get("instance_id", -1))
			if instance_id == pinned_unit:
				pinned_listed = true
			if instance_id == ready_unit:
				ready_listed = true
	assert_false(pinned_listed, "legal actions must exclude pinned attacker")
	assert_true(ready_listed, "legal actions include unpinned ready attacker")
	_require_ok(engine, 1, "declare_attackers", {"attackers": [{"instance_id": ready_unit, "target_seat": 0}]})


func test_pinned_unit_cannot_block_and_is_excluded_from_legal_blockers() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_require_ok(engine, 0, "start_match", {})
	_advance_to_phase(engine, 0, GameStateScript.Phase.DEVELOPMENT)
	var attacker := _spawn_unit(engine, 0, "attacker", 2, 2)
	var pinned_blocker := _spawn_unit(engine, 1, "pinned_blocker", 2, 2)
	var ready_blocker := _spawn_unit(engine, 1, "ready_blocker", 2, 2)
	engine.state.card_instances[str(pinned_blocker)]["pinned"] = true
	_advance_to_phase(engine, 0, GameStateScript.Phase.COMBAT)
	_require_ok(engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]})
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("type", "")), "combat")
	assert_eq(str(pending.get("step", "")), "blocks")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var pinned_listed := false
	var ready_listed := false
	for raw in legal:
		var action: Dictionary = raw
		if str(action.get("type", "")) != "assign_blockers":
			continue
		var payload: Dictionary = action.get("payload", {})
		for raw_assignment in payload.get("assignments", []):
			var assignment: Dictionary = raw_assignment
			var blocker_id := int(assignment.get("blocker_instance_id", -1))
			if blocker_id == pinned_blocker:
				pinned_listed = true
			if blocker_id == ready_blocker:
				ready_listed = true
	assert_false(pinned_listed, "legal actions must exclude pinned blocker")
	assert_true(ready_listed, "legal actions include unpinned ready blocker")
	var hash_before := engine.state.state_hash()
	var rejected := _action(
		engine,
		1,
		"assign_blockers",
		{"assignments": [{"blocker_instance_id": pinned_blocker, "attacker_instance_id": attacker}]}
	)
	assert_false(rejected.get("ok", true), "pinned blocker assignment must be rejected")
	assert_eq(str(rejected.get("error", "")), "INVALID_BLOCKER")
	assert_eq(engine.state.state_hash(), hash_before, "rejected block must not mutate state")
	_require_ok(
		engine,
		1,
		"assign_blockers",
		{"assignments": [{"blocker_instance_id": ready_blocker, "attacker_instance_id": attacker}]}
	)


func test_pin_clears_at_controller_next_turn_start() -> void:
	var pin_dir := _directive_card("dir_pin", "military", [{"op": "pin_unit", "target": {"scope": "opposing_unit"}}])
	var engine := _two_player_engine(
		_deck_of(pin_dir), _deck_of(_unit_card("ind_filler", "industry")), "military", "industry"
	)
	_start_to_development(engine)
	var enemy_unit := _spawn_unit(engine, 1, "enemy_unit", 2, 2)
	_play_directive(engine, 0, "dir_pin", [{"instance_id": enemy_unit}])
	var card: Dictionary = engine.state.card_instances[str(enemy_unit)]
	assert_true(bool(card.get("pinned", false)), "unit pinned during P1 turn")
	_end_turn(engine)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	card = engine.state.card_instances[str(enemy_unit)]
	assert_false(bool(card.get("pinned", false)), "pin clears at controller's next turn start")
	_advance_to_phase(engine, 1, GameStateScript.Phase.COMBAT)
	_require_ok(engine, 1, "declare_attackers", {"attackers": [{"instance_id": enemy_unit, "target_seat": 0}]})


func test_recover_unit_returns_last_unit_from_graveyard_and_resets_state() -> void:
	var recover_dir := _directive_card("dir_recover", "underworld", [{"op": "recover_unit", "count": 1}])
	var engine := _two_player_engine(
		_deck_of(recover_dir), _deck_of(_unit_card("mil_filler", "military")), "underworld", "military"
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var unit_a := _spawn_graveyard_card(engine, 0, "unit_a", "unit")
	var unit_b := _spawn_graveyard_card(engine, 0, "unit_b", "unit")
	var infra := _spawn_graveyard_card(engine, 0, "infra_card", "infrastructure")
	var trailing_dir := _spawn_graveyard_card(engine, 0, "dead_directive", "directive")
	var enemy_grave_unit := _spawn_graveyard_card(engine, 1, "enemy_grave_unit", "unit")
	var unit_b_card: Dictionary = engine.state.card_instances[str(unit_b)]
	unit_b_card["face_up"] = true
	unit_b_card["ready"] = true
	unit_b_card["committed"] = true
	unit_b_card["summoning_sick"] = true
	unit_b_card["damage"] = 2
	var hand_before: int = p1["zones"]["hand"].size()
	var play := _play_directive(engine, 0, "dir_recover")
	assert_true(p1["zones"]["hand"].has(unit_b), "last unit in graveyard returns to hand")
	assert_false(p1["zones"]["hand"].has(unit_a), "older unit stays in graveyard")
	assert_false(p1["zones"]["hand"].has(infra), "non-unit infrastructure stays in graveyard")
	assert_false(p1["zones"]["hand"].has(trailing_dir), "non-unit directive stays in graveyard")
	assert_eq(p1["zones"]["hand"].size(), hand_before, "directive left hand while unit entered hand")
	assert_false(p1["zones"]["graveyard"].has(unit_b), "recovered unit leaves graveyard")
	assert_true(p1["zones"]["graveyard"].has(unit_a))
	assert_true(p1["zones"]["graveyard"].has(infra))
	assert_true(p1["zones"]["graveyard"].has(trailing_dir))
	assert_true(p2["zones"]["graveyard"].has(enemy_grave_unit), "opponent graveyard untouched")
	assert_eq(str(unit_b_card.get("zone", "")), "hand")
	assert_false(bool(unit_b_card.get("face_up", true)), "recovered card is face down in hand")
	assert_false(bool(unit_b_card.get("ready", true)), "recovered card is not ready")
	assert_false(bool(unit_b_card.get("committed", true)), "recovered card is not committed")
	assert_false(bool(unit_b_card.get("summoning_sick", true)), "recovered card is not summoning sick")
	assert_eq(int(unit_b_card.get("damage", -1)), 0, "recovered card damage reset")
	assert_eq(int(unit_b_card.get("power", -1)), 2, "recovered card keeps stats")
	assert_eq(int(unit_b_card.get("toughness", -1)), 2)
	var recovered_events := _events_of_type(play.get("events", []), "card_recovered")
	assert_eq(recovered_events.size(), 1)
	var payload: Dictionary = (recovered_events[0] as Dictionary).get("payload", {})
	assert_eq(int(payload.get("instance_id", -1)), unit_b)
	assert_eq(str(payload.get("card_id", "")), "unit_b")


func test_recover_unit_with_count_recovers_multiple_units_skipping_non_units() -> void:
	var recover_dir := _directive_card("dir_recover_two", "underworld", [{"op": "recover_unit", "count": 2}])
	var engine := _two_player_engine(
		_deck_of(recover_dir), _deck_of(_unit_card("mil_filler", "military")), "underworld", "military"
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var unit_a := _spawn_graveyard_card(engine, 0, "unit_a", "unit")
	var infra := _spawn_graveyard_card(engine, 0, "infra_card", "infrastructure")
	var unit_b := _spawn_graveyard_card(engine, 0, "unit_b", "unit")
	var unit_c := _spawn_graveyard_card(engine, 0, "unit_c", "unit")
	var trailing_dir := _spawn_graveyard_card(engine, 0, "dead_directive", "directive")
	var hand_before: int = p1["zones"]["hand"].size()
	var play := _play_directive(engine, 0, "dir_recover_two")
	assert_eq(p1["zones"]["hand"].size(), hand_before + 1, "net +1 hand for two recovered units")
	assert_true(p1["zones"]["hand"].has(unit_c))
	assert_true(p1["zones"]["hand"].has(unit_b))
	assert_false(p1["zones"]["hand"].has(unit_a), "older third unit remains in graveyard")
	assert_true(p1["zones"]["graveyard"].has(unit_a))
	assert_true(p1["zones"]["graveyard"].has(infra))
	assert_true(p1["zones"]["graveyard"].has(trailing_dir))
	var recovered_events := _events_of_type(play.get("events", []), "card_recovered")
	assert_eq(recovered_events.size(), 2)
	var first_payload: Dictionary = (recovered_events[0] as Dictionary).get("payload", {})
	var second_payload: Dictionary = (recovered_events[1] as Dictionary).get("payload", {})
	assert_eq(int(first_payload.get("instance_id", -1)), unit_c, "topmost unit recovered first")
	assert_eq(int(second_payload.get("instance_id", -1)), unit_b, "next topmost unit recovered second")
	var second_play := _play_directive(engine, 0, "dir_recover_two")
	assert_true(p1["zones"]["hand"].has(unit_a), "remaining unit recovered")
	var second_recovered := _events_of_type(second_play.get("events", []), "card_recovered")
	assert_eq(second_recovered.size(), 1, "recovery stops when no more units remain")


func test_recover_unit_with_empty_or_non_unit_graveyard_is_noop() -> void:
	var recover_dir := _directive_card("dir_recover", "underworld", [{"op": "recover_unit", "count": 1}])
	var engine := _two_player_engine(
		_deck_of(recover_dir), _deck_of(_unit_card("mil_filler", "military")), "underworld", "military"
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = p1["zones"]["hand"].size()
	var first := _play_directive(engine, 0, "dir_recover")
	assert_eq(p1["zones"]["graveyard"].size(), 1, "played directive enters graveyard")
	assert_eq(p1["zones"]["hand"].size(), hand_before - 1, "no card recovered from empty graveyard")
	assert_true(
		_events_of_type(first.get("events", []), "card_recovered").is_empty(), "no recovery event on empty graveyard"
	)
	var infra := _spawn_graveyard_card(engine, 0, "infra_card", "infrastructure")
	var hand_before_second: int = p1["zones"]["hand"].size()
	var second := _play_directive(engine, 0, "dir_recover")
	assert_true(p1["zones"]["graveyard"].has(infra), "non-unit graveyard card untouched")
	assert_false(p1["zones"]["hand"].has(infra))
	assert_eq(p1["zones"]["hand"].size(), hand_before_second - 1, "no unit recovered")
	assert_true(_events_of_type(second.get("events", []), "card_recovered").is_empty(), "non-units are skipped")
	assert_eq(int(p1["zones"]["graveyard"].size()), 3, "two directives and non-unit remain")


func test_recover_unit_clears_stale_pinned_state() -> void:
	var recover_dir := _directive_card("dir_recover", "underworld", [{"op": "recover_unit", "count": 1}])
	var engine := _two_player_engine(
		_deck_of(recover_dir), _deck_of(_unit_card("mil_filler", "military")), "underworld", "military"
	)
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var pinned_grave_unit := _spawn_graveyard_card(engine, 0, "pinned_grave_unit", "unit")
	engine.state.card_instances[str(pinned_grave_unit)]["pinned"] = true
	_play_directive(engine, 0, "dir_recover")
	assert_true(p1["zones"]["hand"].has(pinned_grave_unit), "unit should be recovered")
	var card: Dictionary = engine.state.card_instances[str(pinned_grave_unit)]
	assert_false(bool(card.get("pinned", false)), "recovered card should not carry stale pinned state")


func test_player_view_exposes_shield_and_debt() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_require_ok(engine, 0, "start_match", {})
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var initial_view: Dictionary = engine.get_player_view(0)
	var initial_you: Dictionary = initial_view.get("you", {})
	assert_eq(int(initial_you.get("shield", -1)), 0)
	assert_eq(int(initial_you.get("debt", -1)), 0)
	p1["shield"] = 4
	p1["debt"] = 2
	p2["shield"] = 1
	p2["debt"] = 3
	var view0: Dictionary = engine.get_player_view(0)
	var you0: Dictionary = view0.get("you", {})
	assert_eq(int(you0.get("shield", -1)), 4)
	assert_eq(int(you0.get("debt", -1)), 2)
	var players0: Array = view0.get("players", [])
	assert_eq(players0.size(), 2)
	assert_eq(int((players0[0] as Dictionary).get("shield", -1)), 4)
	assert_eq(int((players0[0] as Dictionary).get("debt", -1)), 2)
	assert_eq(int((players0[1] as Dictionary).get("shield", -1)), 1)
	assert_eq(int((players0[1] as Dictionary).get("debt", -1)), 3)
	var view1: Dictionary = engine.get_player_view(1)
	var you1: Dictionary = view1.get("you", {})
	assert_eq(int(you1.get("shield", -1)), 1)
	assert_eq(int(you1.get("debt", -1)), 3)
	var players1: Array = view1.get("players", [])
	assert_eq(int((players1[0] as Dictionary).get("shield", -1)), 4)
	assert_eq(int((players1[0] as Dictionary).get("debt", -1)), 2)


func test_scenario_probe_records_new_core_mechanics() -> void:
	var result: Dictionary = ScenarioProbeScript.run_all({})
	var errors: Array = result.get("errors", [])
	assert_true(result.get("ok", false), "scenario probe should pass: %s" % str(errors.slice(0, 4)))
	var mechanics: Dictionary = result.get("mechanics", {})
	var ops_defined: Array = mechanics.get("ops_defined", [])
	var ops_exercised: Array = mechanics.get("ops_exercised", [])
	for op in ["create_token", "gain_shield", "add_debt", "pin_unit", "recover_unit"]:
		assert_true(ops_defined.has(op), "probe should define op %s" % op)
		assert_true(ops_exercised.has(op), "probe should exercise op %s" % op)
	var event_totals: Dictionary = mechanics.get("event_totals", {})
	for key in [
		"tokens_created", "shield_gained", "debt_added", "units_pinned", "cards_recovered", "generic_capacity_gained"
	]:
		assert_greater(int(event_totals.get(key, 0)), 0, "probe should observe %s" % key)
