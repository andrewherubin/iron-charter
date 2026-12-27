extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _config(seed: int) -> Dictionary:
	return {
		"match_id": "fuzz_%d" % seed,
		"seed": seed,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": _deck("industry"),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": _deck("military"),
			},
		],
	}


func _deck(faction_id: String) -> Array:
	var cards: Array = []
	for i in range(8):
		(
			cards
			. append(
				{
					"card_id": "%s_u%d" % [faction_id, i],
					"name": "U%d" % i,
					"kind": "unit",
					"factions": [faction_id],
					"cost": {"generic": 0, "pips": {}},
					"power": 1 + (i % 3),
					"toughness": 1 + (i % 2),
				}
			)
		)
	(
		cards
		. append(
			{
				"card_id": "%s_dmg" % faction_id,
				"name": "Dmg",
				"kind": "directive",
				"factions": [faction_id],
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "deal_damage_to_player", "amount": 1, "target": {"scope": "any_opponent"}}],
			}
		)
	)
	(
		cards
		. append(
			{
				"card_id": "%s_draw" % faction_id,
				"name": "Draw",
				"kind": "directive",
				"factions": [faction_id],
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "draw_cards", "count": 1}],
			}
		)
	)
	return cards


func _assert_invariants(engine) -> bool:
	var ok := true
	var state = engine.state
	# life non-negative
	for p in state.players:
		if int(p.get("life", 0)) < 0:
			ok = false
	# no duplicate card instance across zones
	var seen: Dictionary = {}
	for p in state.players:
		for zone_name in state.ZONE_NAMES:
			for iid in p.get("zones", {}).get(zone_name, []):
				var key = str(int(iid))
				if seen.has(key):
					ok = false
				seen[key] = true
	# if game over, winner valid
	if state.game_over:
		if not state.is_draw and int(state.winner_seat) < 0:
			ok = false
	# resources non-negative
	for p in state.players:
		for fid in state.RESOURCE_IDS:
			var r = p.get("resources", {}).get(fid, {})
			if int(r.get("capacity", 0)) < 0 or int(r.get("available", 0)) < 0:
				ok = false
			if int(r.get("available", 0)) > int(r.get("capacity", 0)):
				ok = false
	return ok


func test_random_legal_action_fuzz_1000_games() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var games := 1000
	var total_actions := 0
	for i in range(games):
		var engine = GameEngineScript.create_match(_config(i))
		var steps := 0
		while not engine.state.game_over and steps < 120:
			var pick = LegalActionsScript.pick_valid_action(engine, rng)
			if pick.is_empty():
				break
			var action: Dictionary = (pick as Dictionary).duplicate(true)
			action["action_id"] = engine.state.next_action_id
			var result = engine.submit_action(action)
			assert_true(result.get("ok", false), "fuzz action should be valid: %s" % str(result))
			if not result.get("ok", false):
				break
			assert_true(_assert_invariants(engine), "invariants violated at game %d step %d" % [i, steps])
			if not _assert_invariants(engine):
				break
			steps += 1
			total_actions += 1
		assert_true(steps > 0, "game should make progress")
	assert_true(total_actions > 0, "fuzz should execute actions")
