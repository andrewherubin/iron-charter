extends "res://tests/framework/test_case.gd"
## Regression coverage for Spare Parts (ind_card_05) and parameter-free trigger conditions.
## A destroyed token must not satisfy `destroyed_nontoken`, so Spare Parts cannot replace itself.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")

const CARDS_PATH := "res://data/generations/gen-01/cards/cards.json"
const SPARE_PARTS_ID := "ind_card_05"
const WORKER_TOKEN_ID := "ind_worker_token"
const SPARE_PARTS_TEXT := "Whenever one of your non-token units is destroyed, create a 1/1 Foundry Worker token."


func _load_card_def(card_id: String) -> Dictionary:
	var file := FileAccess.open(CARDS_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Array):
		return {}
	for raw in parsed:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == card_id:
			return raw
	return {}


func _spare_parts_runtime() -> Dictionary:
	var card_def := _load_card_def(SPARE_PARTS_ID)
	assert_false(card_def.is_empty(), "Spare Parts definition should exist")
	if card_def.is_empty():
		return {}
	return ContentRuntimeScript.card_def_to_runtime(card_def)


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


func _filler_deck(faction: String, count: int = 8) -> Array:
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


func _create_engine() -> GameEngine:
	var config := {
		"match_id": "spare_parts",
		"seed": 17,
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


func _place_operation(engine, seat: int, runtime: Dictionary) -> int:
	var player: Dictionary = engine.state.get_player(seat)
	var instance_id: int = engine._create_card_instance(seat, runtime, "operation_zone")
	player["zones"]["operation_zone"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "operation_zone"
	card["face_up"] = false
	return instance_id


func _spawn_unit(engine, seat: int, card_id: String, power: int = 1, toughness: int = 1, abilities: Array = []) -> int:
	var faction := str(engine.state.get_player(seat).get("primary_faction", "industry"))
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": abilities,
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


func _destroy_unit(engine, seat: int, instance_id: int) -> Array:
	var events: Array = []
	var destroyed: bool = engine._destroy_nonleader(engine.state.get_player(seat), instance_id, events, "test")
	assert_true(destroyed, "unit should be destroyed")
	engine._run_checkpoint(events)
	return events


func _battlefield_tokens(engine, seat: int) -> Array:
	var out: Array = []
	for raw_id in engine.state.get_player(seat)["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if bool(card.get("is_token", false)):
			out.append(card)
	return out


func _event_count(events: Array, event_type: String) -> int:
	var count := 0
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			count += 1
	return count


func test_spare_parts_definition_and_runtime_preserve_condition() -> void:
	var card_def := _load_card_def(SPARE_PARTS_ID)
	assert_false(card_def.is_empty(), "Spare Parts definition should exist")
	assert_eq(str(card_def.get("rules_text", "")), SPARE_PARTS_TEXT)
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(card_def)
	assert_eq(str(runtime.get("trigger", "")), "unit_destroyed")
	assert_eq(str(runtime.get("condition", "")), "destroyed_nontoken")
	var effects: Array = runtime.get("effects", [])
	assert_eq(effects.size(), 1)
	var effect: Dictionary = effects[0]
	assert_eq(str(effect.get("op", "")), "create_token")
	assert_eq(str(effect.get("token", "")), WORKER_TOKEN_ID)
	assert_eq(int(effect.get("count", 0)), 1)
	var engine := _create_engine()
	_require_ok(engine, 0, "start_match")
	var op_id := _place_operation(engine, 0, runtime)
	var op_card: Dictionary = engine.state.card_instances[str(op_id)]
	assert_eq(str(op_card.get("condition", "")), "destroyed_nontoken")
	assert_eq(str(op_card.get("trigger", "")), "unit_destroyed")


func test_destroyed_token_does_not_trigger_spare_parts() -> void:
	var engine := _create_engine()
	_require_ok(engine, 0, "start_match")
	var op_id := _place_operation(engine, 0, _spare_parts_runtime())
	var token_id := TokenHelperScript.create_token(engine, 0, WORKER_TOKEN_ID)
	assert_true(token_id > 0, "worker token should be created")
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(p1["zones"]["battlefield"].size(), 1)
	var events := _destroy_unit(engine, 0, token_id)
	assert_eq(p1["zones"]["battlefield"].size(), 0, "no replacement token should be created")
	assert_false(engine.state.card_instances.has(str(token_id)), "destroyed token instance should be erased")
	assert_true(p1["zones"]["operation_zone"].has(op_id), "Spare Parts should stay set after a token death")
	assert_false(p1["zones"]["graveyard"].has(token_id), "token should not enter graveyard")
	assert_eq(_event_count(events, "tokens_created"), 0, "token death must not create tokens")
	assert_eq(_event_count(events, "operation_resolved"), 0, "Spare Parts must not resolve for token death")
	assert_true(engine.state.pending_triggers.is_empty(), "no triggers should remain queued")
	assert_true(engine.state.pending_decision.is_empty(), "no trigger order decision should open")


func test_destroyed_nontoken_triggers_spare_parts() -> void:
	var engine := _create_engine()
	_require_ok(engine, 0, "start_match")
	var op_id := _place_operation(engine, 0, _spare_parts_runtime())
	var victim_id := _spawn_unit(engine, 0, "yard_hand", 2, 2)
	var p1: Dictionary = engine.state.get_player(0)
	var events := _destroy_unit(engine, 0, victim_id)
	assert_false(p1["zones"]["battlefield"].has(victim_id), "victim should leave battlefield")
	assert_true(p1["zones"]["graveyard"].has(victim_id), "non-token victim should enter graveyard")
	assert_false(p1["zones"]["operation_zone"].has(op_id), "Spare Parts should resolve and leave operation zone")
	assert_true(p1["zones"]["graveyard"].has(op_id), "resolved Spare Parts should enter graveyard")
	assert_eq(_event_count(events, "operation_resolved"), 1, "Spare Parts should resolve once")
	var tokens := _battlefield_tokens(engine, 0)
	assert_eq(tokens.size(), 1, "non-token death should create one Foundry Worker token")
	var token: Dictionary = tokens[0]
	assert_eq(str(token.get("card_id", "")), WORKER_TOKEN_ID)
	assert_eq(str(token.get("name", "")), "Foundry Worker")
	assert_eq(int(token.get("power", 0)), 1)
	assert_eq(int(token.get("toughness", 0)), 1)
	assert_true(bool(token.get("is_token", false)), "created worker should be a token")
	assert_true(bool(token.get("ready", false)), "tokens enter ready")
	assert_true(bool(token.get("summoning_sick", false)), "tokens enter with summoning sickness")


func test_multiple_spare_parts_non_token_death_creates_one_token_per_copy() -> void:
	var engine := _create_engine()
	_require_ok(engine, 0, "start_match")
	var runtime := _spare_parts_runtime()
	var op_a := _place_operation(engine, 0, runtime)
	var op_b := _place_operation(engine, 0, runtime)
	var victim_id := _spawn_unit(engine, 0, "yard_hand", 2, 2)
	var p1: Dictionary = engine.state.get_player(0)
	_destroy_unit(engine, 0, victim_id)
	assert_eq(
		str(engine.state.pending_decision.get("type", "")),
		"trigger_order",
		"two Spare Parts triggers require a trigger order choice",
	)
	var triggers: Array = engine.state.pending_decision.get("triggers", [])
	assert_eq(triggers.size(), 2, "one pending trigger per Spare Parts copy")
	assert_true(p1["zones"]["operation_zone"].has(op_a), "first Spare Parts waits for order choice")
	assert_true(p1["zones"]["operation_zone"].has(op_b), "second Spare Parts waits for order choice")
	var chosen_index := int((triggers[0] as Dictionary).get("index", 0))
	_require_ok(engine, 0, "order_triggers", {"trigger_index": chosen_index})
	assert_true(engine.state.pending_decision.is_empty(), "all triggers should resolve after ordering")
	assert_eq(p1["zones"]["operation_zone"].size(), 0, "both Spare Parts should resolve")
	var tokens := _battlefield_tokens(engine, 0)
	assert_eq(tokens.size(), 2, "each Spare Parts copy creates one token")
	for raw_token in tokens:
		var token: Dictionary = raw_token
		assert_eq(str(token.get("card_id", "")), WORKER_TOKEN_ID)
		assert_eq(int(token.get("power", 0)), 1)
		assert_eq(int(token.get("toughness", 0)), 1)
		assert_true(bool(token.get("is_token", false)))


func test_multiple_spare_parts_token_death_creates_no_tokens() -> void:
	var engine := _create_engine()
	_require_ok(engine, 0, "start_match")
	var runtime := _spare_parts_runtime()
	var op_a := _place_operation(engine, 0, runtime)
	var op_b := _place_operation(engine, 0, runtime)
	var token_id := TokenHelperScript.create_token(engine, 0, WORKER_TOKEN_ID)
	var p1: Dictionary = engine.state.get_player(0)
	var events := _destroy_unit(engine, 0, token_id)
	assert_eq(p1["zones"]["battlefield"].size(), 0, "no replacement tokens should be created")
	assert_true(p1["zones"]["operation_zone"].has(op_a), "first Spare Parts stays set")
	assert_true(p1["zones"]["operation_zone"].has(op_b), "second Spare Parts stays set")
	assert_eq(_event_count(events, "tokens_created"), 0, "token death must not create tokens")
	assert_eq(_event_count(events, "operation_resolved"), 0, "no Spare Parts copy should resolve")
	assert_true(engine.state.pending_triggers.is_empty(), "no triggers should remain queued")
	assert_true(engine.state.pending_decision.is_empty(), "no trigger order decision should open")


func test_ability_condition_filters_token_deaths() -> void:
	var watcher_ability := {
		"kind": "triggered",
		"name": "Salvage Watcher",
		"trigger": "unit_destroyed",
		"condition": "destroyed_nontoken",
		"effects": [{"op": "draw_cards", "count": 1}],
	}
	var engine := _create_engine()
	_require_ok(engine, 0, "start_match")
	_spawn_unit(engine, 0, "watcher", 1, 2, [watcher_ability])
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before := int(p1["zones"]["hand"].size())
	var deck_before := int(p1["zones"]["deck"].size())
	var token_id := TokenHelperScript.create_token(engine, 0, WORKER_TOKEN_ID)
	var token_events := _destroy_unit(engine, 0, token_id)
	assert_eq(int(p1["zones"]["hand"].size()), hand_before, "token death must not trigger the condition")
	assert_eq(_event_count(token_events, "ability_trigger_resolved"), 0)
	var victim_id := _spawn_unit(engine, 0, "victim", 1, 1)
	var unit_events := _destroy_unit(engine, 0, victim_id)
	assert_eq(int(p1["zones"]["hand"].size()), hand_before + 1, "non-token death should draw a card")
	assert_eq(int(p1["zones"]["deck"].size()), deck_before - 1, "draw should come from deck")
	assert_eq(_event_count(unit_events, "ability_trigger_resolved"), 1)
