extends "res://tests/framework/test_case.gd"
## Regression: card draws from effects must be appended to the engine event log
## with card identity so telemetry/replay logs include effect-driven draws.

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	var deck: Array = []
	for i in range(8):
		deck.append({"card_id": "ind_card_%d" % i, "name": "Card %d" % i, "kind": "unit", "factions": ["industry"]})
	var deck2: Array = []
	for i in range(8):
		deck2.append({"card_id": "mil_card_%d" % i, "name": "Mil %d" % i, "kind": "unit", "factions": ["military"]})
	return {
		"match_id": "effect_draw_log",
		"seed": 7,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "ind_draw",
						"name": "Production Surge",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects": [{"op": "draw_cards", "count": 2}],
					},
					{"card_id": "ind_anchor", "name": "Anchor", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_anchor2", "name": "Anchor 2", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_anchor3", "name": "Anchor 3", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_anchor4", "name": "Anchor 4", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_anchor5", "name": "Anchor 5", "kind": "unit", "factions": ["industry"]},
					{"card_id": "ind_anchor6", "name": "Anchor 6", "kind": "unit", "factions": ["industry"]},
				],
			},
			{"name": "P2", "primary_faction": "military", "deck_config": deck2},
		],
	}


func test_effect_draw_events_are_logged_with_card_id() -> void:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var directive_id := -1
	for raw in engine.state.get_player(0).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw)), {})
		if str(card.get("card_id", "")) == "ind_draw":
			directive_id = int(raw)
			break
	assert_true(directive_id >= 0, "directive should be in hand")
	var play := (
		engine
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": directive_id, "payment": {}},
			}
		)
	)
	assert_true(play.get("ok", false), "directive should play: %s" % str(play))
	var effect_draws: Array = []
	for ev in engine.event_log:
		if (
			ev is Dictionary
			and str(ev.get("type", "")) == "card_drawn"
			and str(ev.get("payload", {}).get("context", {}).get("source", "")) == "effect"
		):
			effect_draws.append(ev)
	assert_eq(effect_draws.size(), 2, "both effect draws should be in event_log")
	for ev in effect_draws:
		assert_true(
			str(ev.get("payload", {}).get("card_id", "")) != "",
			"effect draw event should carry card_id",
		)
	assert_true(
		effect_draws[0].has("turn_number") and effect_draws[0].has("phase"),
		"effect draw event should match standard event shape"
	)
