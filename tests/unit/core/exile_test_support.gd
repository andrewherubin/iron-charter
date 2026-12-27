extends "res://tests/framework/test_case.gd"
## Shared fixtures and deterministic helpers for the exile test suites.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const EffectExecutorScript = preload("res://src/core/effect_executor.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const ScenarioMetricsScript = preload("res://src/sim/scenario_metrics.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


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
			]
		)
	)


func _unit_card(
	card_id: String, faction: String, power: int = 1, toughness: int = 1, abilities: Array = []
) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": abilities.duplicate(true),
	}


func _infra_card(card_id: String, faction: String, abilities: Array = []) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "infrastructure",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"abilities": abilities.duplicate(true),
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


func _leader_config(faction: String, abilities: Array = []) -> Dictionary:
	return {
		"card_id": "test_leader",
		"name": "Test Leader",
		"kind": "leader",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"abilities": abilities.duplicate(true),
	}


func _deck_of(card: Dictionary, count: int = 8) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(card.duplicate(true))
	return deck


func _player(player_name: String, faction: String, deck: Array, options: Dictionary = {}) -> Dictionary:
	var player := {
		"name": player_name,
		"primary_faction": faction,
		"deck_config": deck,
	}
	for key in options.keys():
		player[key] = options[key]
	return player


func _create_engine(players: Array, seed_value: int = 4321) -> GameEngine:
	var config := {
		"match_id": "exile",
		"seed": seed_value,
		"first_player_seat": 0,
		"token_defs": _token_defs(),
		"players": players,
	}
	var engine = GameEngineScript.create_match(config)
	assert_eq(engine.state.phase, GameStateScript.Phase.SETUP, "match config should be accepted")
	return engine


func _two_player_engine(
	p1_deck: Array,
	p2_deck: Array,
	p1_options: Dictionary = {},
	p2_options: Dictionary = {},
	p1_faction: String = "industry",
	p2_faction: String = "military",
	seed_value: int = 4321
) -> GameEngine:
	return _create_engine(
		[
			_player("P1", p1_faction, p1_deck, p1_options),
			_player("P2", p2_faction, p2_deck, p2_options),
		],
		seed_value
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


func _play_directive(engine, seat: int, card_id: String, targets: Array = []) -> Dictionary:
	var instance_id := _find_in_hand(engine, seat, card_id)
	assert_true(instance_id >= 0, "%s should be in seat %d hand" % [card_id, seat])
	var payload := {"instance_id": instance_id, "payment": {}}
	if not targets.is_empty():
		payload["targets"] = targets
	return _require_ok(engine, seat, "play_directive", payload)


func _ensure_manual_resources(engine, seat: int) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	for faction_id in GameStateScript.FACTION_IDS:
		player["resources"][faction_id] = {"capacity": 9, "available": 9}


func _spawn_permanent(
	engine, seat: int, card_id: String, kind: String = "unit", power: int = 1, toughness: int = 1, abilities: Array = []
) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": kind,
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": abilities.duplicate(true),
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


func _spawn_graveyard_card(engine, seat: int, card_id: String, kind: String = "unit") -> int:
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


func _spawn_exile_card(engine, seat: int, card_id: String, kind: String = "unit") -> int:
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
	var instance_id: int = engine._create_card_instance(seat, config, "exile")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["exile"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "exile"
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return instance_id


func _apply_effect(
	engine, actor: int, effect: Dictionary, target: Dictionary = {}, source: Dictionary = {}
) -> Dictionary:
	var events: Array = []
	var result := EffectExecutorScript.apply_effect(engine, actor, effect, source, events, target, {})
	result["events"] = events
	return result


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


func _event_index(events: Array, event_type: String, payload_key: String = "", payload_value: String = "") -> int:
	for i in range(events.size()):
		if not (events[i] is Dictionary):
			continue
		var ev: Dictionary = events[i]
		if str(ev.get("type", "")) != event_type:
			continue
		if payload_key != "":
			var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
			if str(payload.get(payload_key, "")) != payload_value:
				continue
		return i
	return -1


func _events_since(engine, baseline: int) -> Array:
	var out: Array = []
	for i in range(baseline, engine.event_log.size()):
		out.append(engine.event_log[i])
	return out


func _destroy_trigger_abilities() -> Array:
	return [
		{
			"kind": "triggered",
			"trigger": "unit_destroyed",
			"effects": [{"op": "gain_shield", "amount": 3}],
		}
	]


func _deploy_unit_trigger_abilities() -> Array:
	return [
		{
			"kind": "triggered",
			"trigger": "unit_deployed",
			"effects": [{"op": "gain_shield", "amount": 2}],
		}
	]


func _directive_exile(card_id: String = "dir_exile", scope: String = "any_permanent") -> Dictionary:
	return _directive_card(card_id, "underworld", [{"op": "exile", "target": {"scope": scope}}])


func _directive_blink(card_id: String = "dir_blink", scope: String = "friendly_permanent") -> Dictionary:
	return _directive_card(card_id, "government", [{"op": "blink", "target": {"scope": scope}}])


func _directive_ward(card_id: String = "dir_ward", scope: String = "friendly_unit") -> Dictionary:
	return _directive_card(card_id, "government", [{"op": "exile_on_death", "target": {"scope": scope}}])


func _directive_return(card_id: String = "dir_return", scope: String = "own_exile_card") -> Dictionary:
	return _directive_card(card_id, "commerce", [{"op": "return_from_exile", "target": {"scope": scope}}])


func _run_exile_script() -> GameEngine:
	var engine := _two_player_engine(_deck_of(_directive_exile()), _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var victim := _spawn_permanent(engine, 1, "victim_unit", "unit", 2, 2)
	_play_directive(engine, 0, "dir_exile", [{"instance_id": victim}])
	return engine
