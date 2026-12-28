extends "res://tests/framework/test_case.gd"
## Hidden-information projection tests for PlayerView (GAME_RULES §11, I-10).
## Every seat view must omit the match seed and opponent hidden zones, redact
## owner-only pending decisions, and stay independent of RNG/debug seed state.

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const PlayerViewScript = preload("res://src/core/state/player_view.gd")

const FACTIONS := ["industry", "military", "commerce", "government", "underworld"]


func _secret_card(seat: int, index: int, faction: String) -> Dictionary:
	return {
		"card_id": "HIDDENCARD_%d_%d_XYZ" % [seat, index],
		"name": "HIDDENNAME_%d_%d_XYZ" % [seat, index],
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
	}


func _secret_deck(seat: int, faction: String, count: int = 12) -> Array:
	var cards: Array = []
	for i in range(count):
		cards.append(_secret_card(seat, i, faction))
	return cards


func _match_config(seat_count: int, seed_value: int = 101) -> Dictionary:
	var players: Array = []
	for seat in range(seat_count):
		var faction := str(FACTIONS[seat % FACTIONS.size()])
		(
			players
			. append(
				{
					"name": "P%d" % (seat + 1),
					"primary_faction": faction,
					"deck_config": _secret_deck(seat, faction),
				}
			)
		)
	return {"match_id": "hidden_%d" % seat_count, "seed": seed_value, "players": players}


func _start_match(engine) -> void:
	var result: Dictionary = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(result.get("ok", false), "match should start: %s" % str(result))


func _contains_key_recursive(value: Variant, key_name: String) -> bool:
	if value is Dictionary:
		var dict: Dictionary = value
		if dict.has(key_name):
			return true
		for key in dict.keys():
			if _contains_key_recursive(dict[key], key_name):
				return true
	elif value is Array:
		for item in value:
			if _contains_key_recursive(item, key_name):
				return true
	return false


func _collect_instance_ids(value: Variant, out: Array) -> void:
	if value is Dictionary:
		var dict: Dictionary = value
		for raw_key in dict.keys():
			var key := str(raw_key)
			if key.ends_with("instance_id"):
				var raw_value = dict[raw_key]
				if raw_value is int or raw_value is float:
					out.append(int(raw_value))
			_collect_instance_ids(dict[raw_key], out)
	elif value is Array:
		for item in value:
			_collect_instance_ids(item, out)


func _find_card_anywhere(engine, seat: int, card_id: String) -> int:
	var player: Dictionary = engine.state.get_player(seat)
	for zone_name in ["hand", "deck", "battlefield"]:
		for raw_id in player.get("zones", {}).get(zone_name, []):
			var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
			if str(card.get("card_id", "")) == card_id:
				return int(raw_id)
	return -1


func _place_ready_on_battlefield(engine, seat: int, instance_id: int) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	for zone_name in ["hand", "deck"]:
		var zone: Array = player.get("zones", {}).get(zone_name, [])
		var at := zone.find(instance_id)
		if at >= 0:
			zone.remove_at(at)
	if not player["zones"]["battlefield"].has(instance_id):
		player["zones"]["battlefield"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = false


func _view_json(view: Dictionary) -> String:
	return JSON.stringify(GameStateScript.canonicalize(view))


func _assert_deep_seat_view_redacted(engine, seat: int) -> Dictionary:
	var view: Dictionary = engine.get_player_view(seat)
	assert_false(view.has("seed"), "seat %d view must not expose seed at top level" % seat)
	assert_false(_contains_key_recursive(view, "seed"), "seat %d view must not contain any seed key" % seat)
	var serialized := _view_json(view)
	assert_false(serialized.contains('"seed"'), "seat %d serialized view must not contain seed" % seat)
	var visible_instance_ids: Array = []
	_collect_instance_ids(view, visible_instance_ids)
	for other in range(engine.state.players.size()):
		if other == seat:
			continue
		for zone_name in ["hand", "deck"]:
			for raw_id in engine.state.players[other].get("zones", {}).get(zone_name, []):
				var iid := int(raw_id)
				var card: Dictionary = engine.state.card_instances.get(str(iid), {})
				var card_id := str(card.get("card_id", ""))
				var card_name := str(card.get("name", ""))
				assert_true(card_id != "", "test fixture hidden card should have a card_id")
				assert_false(
					serialized.contains(card_id),
					"seat %d view must not contain opponent %s card_id %s" % [seat, zone_name, card_id]
				)
				assert_false(
					serialized.contains(card_name),
					"seat %d view must not contain opponent %s card name %s" % [seat, zone_name, card_name]
				)
				assert_false(
					visible_instance_ids.has(iid),
					"seat %d view must not expose opponent %s instance id %d" % [seat, zone_name, iid]
				)
	return view


func _assert_own_hand_visible(engine, seat: int) -> void:
	var view: Dictionary = engine.get_player_view(seat)
	var own: Dictionary = view.get("you", {}) if view.get("you", {}) is Dictionary else {}
	var hand: Dictionary = (own.get("zones", {}) as Dictionary).get("hand", {})
	assert_true(hand.has("cards"), "own hand should be projected with cards for seat %d" % seat)
	var hand_ids: Array = engine.state.players[seat].get("zones", {}).get("hand", [])
	if not hand_ids.is_empty():
		var first_card: Dictionary = engine.state.card_instances[str(int(hand_ids[0]))]
		assert_true(
			_view_json(view).contains(str(first_card.get("card_id", ""))),
			"own hand card identity should be visible to seat %d" % seat
		)


func test_two_seat_views_hide_seed_and_opponent_hidden_zones() -> void:
	var engine = GameEngineScript.create_match(_match_config(2))
	_start_match(engine)
	for seat in range(2):
		_assert_deep_seat_view_redacted(engine, seat)
		_assert_own_hand_visible(engine, seat)
	var view0: Dictionary = engine.get_player_view(0)
	var opponent: Dictionary = view0["players"][1]
	assert_eq(int(opponent["zone_counts"]["hand"]), 5, "opponent hand size stays public")
	assert_false((opponent["zones"]["hand"] as Dictionary).has("cards"), "opponent hand cards stay hidden")
	assert_false((opponent["zones"]["deck"] as Dictionary).has("cards"), "opponent deck cards stay hidden")


func test_ffa_seat_views_hide_seed_and_opponent_hidden_zones() -> void:
	var engine = GameEngineScript.create_match(_match_config(4))
	_start_match(engine)
	for seat in range(4):
		var view := _assert_deep_seat_view_redacted(engine, seat)
		_assert_own_hand_visible(engine, seat)
		assert_eq((view["players"] as Array).size(), 4, "FFA view should list all four players")


func test_pending_operation_trigger_is_redacted_for_non_owner_seats() -> void:
	var config := _match_config(2)
	config["players"][0]["deck_config"] = [
		{
			"card_id": "OP_SECRET_ZAP",
			"name": "OP_SECRET_ZAP_NAME",
			"kind": "operation",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}},
			"trigger": "turn_started",
			"may": false,
			"effects":
			[
				{
					"op": "deal_damage_to_player",
					"amount": 2,
					"target": {"scope": "any_opponent", "min": 1, "max": 1},
				}
			],
		},
		_secret_card(0, 1, "industry"),
		_secret_card(0, 2, "industry"),
		_secret_card(0, 3, "industry"),
		_secret_card(0, 4, "industry"),
	]
	var engine = GameEngineScript.create_match(config)
	_start_match(engine)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var op_id := _find_card_anywhere(engine, 0, "OP_SECRET_ZAP")
	assert_true(op_id != -1, "operation should be in opening hand")
	var set_result: Dictionary = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "set_operation", "payload": {"instance_id": op_id, "payment": {}}}
	)
	assert_true(set_result.get("ok", false), "operation should set: %s" % str(set_result))
	for _i in range(10):
		var actor := int(engine.state.active_seat)
		var advance: Dictionary = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": actor,
					"type": "end_phase",
					"payload": {},
				}
			)
		)
		assert_true(advance.get("ok", false), "advance failed: %s" % str(advance))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "operation_trigger")
	assert_eq(int(engine.state.pending_decision.get("seat", -1)), 0)
	var owner_view: Dictionary = engine.get_player_view(0)
	var owner_pending: Dictionary = owner_view.get("pending_decision", {})
	assert_true(owner_pending.has("instance_id"), "owner should see operation decision identity")
	assert_eq(int(owner_pending.get("instance_id", -1)), op_id)
	assert_true(owner_pending.has("trigger"), "owner should see operation trigger metadata")
	assert_true(owner_pending.has("context"), "owner should see operation decision context")
	var opponent_view := _assert_deep_seat_view_redacted(engine, 1)
	var opponent_pending: Dictionary = opponent_view.get("pending_decision", {})
	assert_eq(opponent_pending, {"type": "operation_trigger", "seat": 0}, "opponent gets minimal pending marker")
	var opponent_serialized := _view_json(opponent_view)
	assert_false(opponent_serialized.contains("OP_SECRET_ZAP"), "opponent view must hide face-down operation identity")
	assert_false(opponent_serialized.contains("OP_SECRET_ZAP_NAME"), "opponent view must hide operation name")
	var op_zone: Dictionary = opponent_view["players"][0]["zones"]["operation_zone"]
	assert_eq(int(op_zone.get("count", 0)), 1)
	var op_card: Dictionary = (op_zone.get("cards", []) as Array)[0]
	assert_true(bool(op_card.get("face_down", false)), "opponent sees face-down marker")
	assert_false(op_card.has("card_id"), "opponent operation card must not expose card_id")
	assert_false(op_card.has("instance_id"), "opponent operation card must not expose instance_id")
	var pending_serialized := JSON.stringify(GameStateScript.canonicalize(opponent_pending))
	for forbidden in ["instance_id", "trigger", "context", "effects", "may"]:
		assert_false(
			pending_serialized.contains('"%s"' % forbidden), "opponent pending marker must not expose %s" % forbidden
		)


func test_pending_ability_trigger_is_redacted_for_non_owner_seats() -> void:
	var config := _match_config(2)
	config["players"][0]["deck_config"][0] = {
		"card_id": "ATT_PUBLIC",
		"name": "Att",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
	}
	config["players"][1]["deck_config"][0] = {
		"card_id": "GUARD_PUBLIC",
		"name": "Guard",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Shot",
				"trigger": "attacked",
				"effects":
				[
					{
						"op": "deal_damage_to_player",
						"amount": 2,
						"target": {"scope": "any_opponent", "min": 1, "max": 1},
					}
				],
			}
		],
	}
	var engine = GameEngineScript.create_match(config)
	_start_match(engine)
	var attacker_id := _find_card_anywhere(engine, 0, "ATT_PUBLIC")
	var guard_id := _find_card_anywhere(engine, 1, "GUARD_PUBLIC")
	assert_true(attacker_id != -1 and guard_id != -1, "fixture cards should exist")
	_place_ready_on_battlefield(engine, 0, attacker_id)
	_place_ready_on_battlefield(engine, 1, guard_id)
	for _i in range(3):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	var attack: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": attacker_id, "target_seat": 1}]},
			}
		)
	)
	assert_true(attack.get("ok", false), "attack should declare: %s" % str(attack))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "ability_trigger")
	assert_eq(int(engine.state.pending_decision.get("seat", -1)), 1)
	var owner_view: Dictionary = engine.get_player_view(1)
	var owner_pending: Dictionary = owner_view.get("pending_decision", {})
	assert_eq(int(owner_pending.get("source_instance_id", -1)), guard_id, "owner sees trigger source")
	assert_true(owner_pending.has("effects"), "owner sees triggered ability effects")
	assert_true(owner_pending.has("context"), "owner sees trigger context")
	var opponent_view := _assert_deep_seat_view_redacted(engine, 0)
	var opponent_pending: Dictionary = opponent_view.get("pending_decision", {})
	assert_eq(opponent_pending, {"type": "ability_trigger", "seat": 1}, "opponent gets minimal pending marker")
	assert_eq(opponent_pending.keys().size(), 2, "opponent pending marker has only type/seat keys")
	var pending_serialized := JSON.stringify(GameStateScript.canonicalize(opponent_pending))
	for forbidden in ["source_instance_id", "ability_index", "trigger", "effects", "context"]:
		assert_false(
			pending_serialized.contains('"%s"' % forbidden), "opponent pending marker must not expose %s" % forbidden
		)


func test_pending_trigger_order_remains_redacted_for_non_owner_seats() -> void:
	var config := _match_config(2)
	config["players"][0]["deck_config"][0] = {
		"card_id": "TWIN_ATTACKER",
		"name": "Twin",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"abilities":
		[
			{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 1}]},
			{"kind": "triggered", "trigger": "attack_declared", "effects": [{"op": "gain_life", "amount": 2}]},
		],
	}
	var engine = GameEngineScript.create_match(config)
	_start_match(engine)
	var attacker_id := _find_card_anywhere(engine, 0, "TWIN_ATTACKER")
	assert_true(attacker_id != -1, "twin attacker should exist")
	_place_ready_on_battlefield(engine, 0, attacker_id)
	for _i in range(3):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	var attack: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": attacker_id, "target_seat": 1}]},
			}
		)
	)
	assert_true(attack.get("ok", false), "attack should declare: %s" % str(attack))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "trigger_order")
	var owner_pending: Dictionary = engine.get_player_view(0).get("pending_decision", {})
	assert_eq((owner_pending.get("triggers", []) as Array).size(), 2, "owner sees trigger candidates")
	var opponent_view := _assert_deep_seat_view_redacted(engine, 1)
	var opponent_pending: Dictionary = opponent_view.get("pending_decision", {})
	assert_eq(
		opponent_pending, {"type": "trigger_order", "seat": 0, "count": 2}, "opponent only sees trigger order count"
	)
	var pending_serialized := JSON.stringify(GameStateScript.canonicalize(opponent_pending))
	for forbidden in ["triggers", "source_instance_id", "ability_index", "TWIN_ATTACKER"]:
		assert_false(pending_serialized.contains(forbidden), "opponent trigger order must not expose %s" % forbidden)


func test_combat_pending_is_public_and_views_stay_redacted() -> void:
	var config := _match_config(2)
	config["players"][0]["deck_config"][0] = {
		"card_id": "PUBLIC_ATTACKER",
		"name": "Public Attacker",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
	}
	var engine = GameEngineScript.create_match(config)
	_start_match(engine)
	var attacker_id := _find_card_anywhere(engine, 0, "PUBLIC_ATTACKER")
	assert_true(attacker_id != -1, "attacker should exist")
	_place_ready_on_battlefield(engine, 0, attacker_id)
	for _i in range(3):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	var attack: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": attacker_id, "target_seat": 1}]},
			}
		)
	)
	assert_true(attack.get("ok", false), "attack should declare: %s" % str(attack))
	assert_eq(str(engine.state.pending_decision.get("type", "")), "combat")
	var expected := JSON.stringify(GameStateScript.canonicalize(engine.state.pending_decision))
	for seat in range(2):
		var view := _assert_deep_seat_view_redacted(engine, seat)
		var pending: Dictionary = view.get("pending_decision", {})
		assert_eq(
			JSON.stringify(GameStateScript.canonicalize(pending)),
			expected,
			"combat decision is public and complete for seat %d" % seat
		)


func test_seat_view_content_is_independent_of_seed_and_rng_state() -> void:
	var engine = GameEngineScript.create_match(_match_config(2))
	_start_match(engine)
	for seat in range(2):
		var base_view: Dictionary = PlayerViewScript.build(engine.state, seat)
		var base_json := _view_json(base_view)
		var state_a = engine.state.clone()
		state_a.seed = 1
		var rng_a: Array[int] = [111, 222, 333, 444]
		state_a.rng_state = rng_a
		var state_b = engine.state.clone()
		state_b.seed = 2147483000
		var rng_b: Array[int] = [9, 8, 7, 6]
		state_b.rng_state = rng_b
		assert_eq(
			_view_json(PlayerViewScript.build(state_a, seat)),
			base_json,
			"seat %d view must not depend on match seed or RNG state" % seat
		)
		assert_eq(
			_view_json(PlayerViewScript.build(state_b, seat)),
			base_json,
			"seat %d view must not change with a different debug seed" % seat
		)
	# Mutating the live host state's seed/RNG fields must not alter get_player_view either.
	var before_view := _view_json(engine.get_player_view(0))
	engine.state.seed = 987654321
	var mutated_rng: Array[int] = [1, 2, 3, 4]
	engine.state.rng_state = mutated_rng
	assert_eq(_view_json(engine.get_player_view(0)), before_view, "live seat view ignores seed/RNG mutation")


func test_regression_player_view_seed_leak_removed() -> void:
	var engine = GameEngineScript.create_match(_match_config(2))
	_start_match(engine)
	var view: Dictionary = engine.get_player_view(0)
	assert_false(view.has("seed"), "PlayerView must not expose the match seed")
	assert_false(_contains_key_recursive(view, "seed"), "PlayerView must not expose seed anywhere")
	assert_false(_view_json(view).contains('"seed"'), "serialized PlayerView must omit seed")
	assert_eq(int(engine.state.seed), 101, "host state keeps the match seed")
	var snapshot: Dictionary = engine.serialize()
	var state_dict: Dictionary = snapshot.get("state", {})
	assert_eq(int(state_dict.get("seed", -1)), 101, "host/debug snapshot keeps the match seed")
