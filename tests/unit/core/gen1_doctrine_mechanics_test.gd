extends "res://tests/framework/test_case.gd"
## Regression tests for new Gen-1 Doctrine and Directive engine interactions.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _filler(faction: String, count: int) -> Array:
	var cards: Array = []
	for i in range(count):
		cards.append({"card_id": "f_%s_%d" % [faction, i], "name": "Filler", "kind": "unit", "factions": [faction]})
	return cards


func _find_legal(engine, action_type: String) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == action_type:
			return raw
	return {}


func _to_development(engine) -> void:
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	for _i in range(2):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)


func test_open_ledger_extra_activation_resets_doctrine_once_per_turn() -> void:
	var doctrine := {
		"id": "com_doctrine_1",
		"cost": {"generic": 2, "pips": {"commerce": 1}},
		"timing": "development",
		"effects":
		[
			{"op": "draw_cards", "count": 2},
			{
				"op": "deal_damage_to_player",
				"amount": 2,
				"target": {"scope": "any_opponent", "min": 0, "max": 6, "optional": false, "restrictions": []},
				"each": true,
			},
			{"op": "extra_activation"},
		],
		"persistent_effects":
		[
			{"op": "gain_resource_capacity", "faction": "commerce", "amount": 1},
			{"op": "draw_cards", "count": 1},
		],
	}
	var config := {
		"match_id": "open_ledger",
		"seed": 7,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "commerce",
				"doctrine_id": "com_doctrine_1",
				"doctrine_config": doctrine,
				"deck_config": _filler("commerce", 12),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": _filler("military", 12),
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	var p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["commerce"]["capacity"]), 2, "persistent capacity applies at setup")
	assert_eq(p1["zones"]["hand"].size(), 6, "persistent setup draw adds one opening card")
	_to_development(engine)
	p1["resources"]["commerce"]["available"] = 10
	var first := _find_legal(engine, "activate_doctrine")
	assert_false(first.is_empty(), "doctrine should be activatable")
	var first_result = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": first["payload"],
			}
		)
	)
	assert_true(first_result.get("ok", false), "first activation should succeed: %s" % str(first_result))
	assert_false(bool(p1["turn"]["doctrine_activated"]), "extra_activation resets the Doctrine flag")
	var after_first := _find_legal(engine, "activate_doctrine")
	assert_false(after_first.is_empty(), "a second activation is legal after extra_activation")
	var second_result = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": after_first["payload"],
			}
		)
	)
	assert_true(second_result.get("ok", false), "second activation should succeed: %s" % str(second_result))
	assert_eq(int(engine.state.get_player(1)["life"]), 26, "two activations drain each opponent 2 twice")


func test_directive_extra_processing_allows_second_process() -> void:
	var overtime := {
		"card_id": "rolling_overtime",
		"name": "Rolling Overtime",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_resource_capacity", "faction": "industry", "amount": 3}, {"op": "extra_processing"}],
	}
	var filler_units := _filler("industry", 4)
	var config := {
		"match_id": "extra_processing",
		"seed": 8,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": [overtime] + filler_units},
			{"name": "P2", "primary_faction": "military", "deck_config": _filler("military", 12)},
		],
	}
	var engine = GameEngineScript.create_match(config)
	_to_development(engine)
	var p1 = engine.state.get_player(0)
	var first_process := _find_legal(engine, "process_card")
	assert_false(first_process.is_empty(), "a first process should be legal")
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "process_card",
					"payload": first_process["payload"],
				}
			)
			. get("ok", false)
		)
	)
	assert_true(bool(p1["turn"]["has_processed"]))
	assert_true(_find_legal(engine, "process_card").is_empty(), "process is once per turn before the reset")
	var play := _find_legal(engine, "play_directive")
	assert_false(play.is_empty(), "Rolling Overtime should be playable from hand")
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "play_directive",
					"payload": play["payload"],
				}
			)
			. get("ok", false)
		)
	)
	assert_false(bool(p1["turn"]["has_processed"]), "extra_processing clears the processing flag")
	var second_process := _find_legal(engine, "process_card")
	assert_false(second_process.is_empty(), "a second process becomes legal after the reset")
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "process_card",
					"payload": second_process["payload"],
				}
			)
			. get("ok", false)
		)
	)
	assert_eq((p1["zones"]["processing_zone"] as Array).size(), 2, "two units were processed this turn")
