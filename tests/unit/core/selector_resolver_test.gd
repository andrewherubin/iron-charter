extends "res://tests/framework/test_case.gd"
## RESET-11 shared SelectorResolver / SelectorPredicates acceptance tests.

const Fixture = preload("res://tests/unit/core/selector_test_fixture.gd")
const SelectorResolverScript = preload("res://src/core/selector_resolver.gd")
const SelectorPredicatesScript = preload("res://src/core/selector_predicates.gd")
const ExpressionEvaluatorScript = preload("res://src/core/expression_evaluator.gd")
const EffectTargetingScript = preload("res://src/core/effect_targeting.gd")
const StatEffectsScript = preload("res://src/core/stat_effects.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _selector(
	controller: String, zone: String, kinds: Array, filters: Array = [], extra: Dictionary = {}
) -> Dictionary:
	var selector := {"controller": controller, "zone": zone, "kinds": kinds, "filters": filters}
	for key in extra.keys():
		selector[key] = extra[key]
	return selector


func _player_selector(controller: String, filters: Array = []) -> Dictionary:
	return _selector(controller, "player", ["player"], filters)


func _card_matches_filter(state, actor: int, iid: int, filter: Dictionary, context: Dictionary = {}) -> bool:
	var card: Dictionary = state.card_instances.get(str(iid), {})
	return SelectorPredicatesScript.filter_passes(state, actor, Fixture.card_item(card), filter, context)


func test_controller_relations_cards_and_players() -> void:
	var engine = Fixture.new_engine(4, true)
	var state = engine.state
	Fixture.add_card(engine, 0, 100, "battlefield", {"power": 1})
	Fixture.add_card(engine, 0, 101, "battlefield", {})
	Fixture.add_card(engine, 2, 102, "battlefield", {})
	Fixture.add_card(engine, 1, 103, "battlefield", {})
	Fixture.add_card(engine, 1, 104, "battlefield", {"kind": "infrastructure"})
	Fixture.add_card(engine, 0, 113, "battlefield", {"kind": "leader"})
	Fixture.add_card(engine, 0, 114, "battlefield", {"is_token": true})
	Fixture.add_card(engine, 0, 115, "battlefield", {"owner_seat": 1})
	Fixture.add_card(engine, 3, 120, "battlefield", {})
	var battlefield_cards := ["card"]
	var source_ctx := {"source_instance_id": 100}
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("self", "battlefield", battlefield_cards), source_ctx),
		[100]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "battlefield", battlefield_cards)),
		[100, 101, 113, 114, 115]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("opposing", "battlefield", battlefield_cards)),
		[103, 104, 120]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("any", "battlefield", battlefield_cards)),
		[100, 101, 102, 103, 104, 113, 114, 115, 120]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("owner", "battlefield", battlefield_cards)),
		[100, 101, 113, 114]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("event_subject", "battlefield", battlefield_cards), {"event_subject_instance_id": 104}
		),
		[104]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("defending_player", "battlefield", battlefield_cards), {"defending_seat": 1}
		),
		[103, 104]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("attacking_player", "battlefield", battlefield_cards), {"attacking_seat": 2}
		),
		[102]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("active_player", "battlefield", battlefield_cards)),
		[100, 101, 113, 114, 115]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("target_player", "battlefield", battlefield_cards), {"target_seat": 3}
		),
		[120]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("target_opponent", "battlefield", battlefield_cards)),
		[103, 104, 120]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("target_opponent", "battlefield", battlefield_cards), {"target_opponent_seat": 1}
		),
		[103, 104]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("each_opponent", "battlefield", battlefield_cards)),
		[103, 104, 120]
	)
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("self")), [0])
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("friendly")), [0, 2])
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("opposing")), [1, 3])
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("any")), [0, 1, 2, 3])
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("owner")), [0])
	assert_eq(
		SelectorResolverScript.legal_players(state, 0, _player_selector("event_subject"), {"event_subject_seat": 2}),
		[2]
	)
	assert_eq(
		SelectorResolverScript.legal_players(state, 0, _player_selector("defending_player"), {"defending_seat": 1}), [1]
	)
	assert_eq(
		SelectorResolverScript.legal_players(state, 0, _player_selector("attacking_player"), {"attacking_seat": 2}), [2]
	)
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("active_player")), [0])
	assert_eq(
		SelectorResolverScript.legal_players(state, 0, _player_selector("target_player"), {"target_seat": 3}), [3]
	)
	assert_eq(
		SelectorResolverScript.legal_players(
			state, 0, _player_selector("target_opponent"), {"target_opponent_seat": 1}
		),
		[1]
	)
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("target_opponent")), [1, 3])
	assert_eq(SelectorResolverScript.legal_players(state, 0, _player_selector("each_opponent")), [1, 3])
	var legacy_cases := {
		"self": [0],
		"any_player": [0, 1, 2, 3],
		"any_opponent": [1, 3],
		"teammate": [2],
		"active_player": [0],
	}
	for scope in legacy_cases.keys():
		var legacy_selector: Dictionary = SelectorResolverScript.selector_from_legacy_scope(str(scope), [], {}, true)
		assert_eq(
			SelectorResolverScript.legal_players(state, 0, legacy_selector),
			legacy_cases[scope],
			"legacy player scope parity: %s" % str(scope)
		)
	var defending_selector: Dictionary = SelectorResolverScript.selector_from_legacy_scope(
		"defending_player", [], {}, true
	)
	assert_eq(SelectorResolverScript.legal_players(state, 0, defending_selector, {"defending_seat": 1}), [1])
	assert_true(
		bool(
			SelectorResolverScript.normalize_selector(_selector("each_opponent", "player", ["player"])).get(
				"all", false
			)
		),
		"each_opponent normalizes to an all-target selector"
	)


func test_zones_kinds_and_legacy_scope_mapping() -> void:
	var engine = Fixture.new_engine(2)
	var state = engine.state
	Fixture.add_card(engine, 0, 200, "battlefield", {})
	Fixture.add_card(engine, 0, 201, "battlefield", {"kind": "leader"})
	Fixture.add_card(engine, 0, 202, "battlefield", {"kind": "infrastructure"})
	Fixture.add_card(engine, 0, 203, "hand", {"face_up": false})
	Fixture.add_card(engine, 0, 204, "processing_zone", {"face_up": true})
	Fixture.add_card(engine, 0, 205, "graveyard", {"face_up": true})
	Fixture.add_card(engine, 0, 206, "operation_zone", {"face_up": true, "kind": "operation"})
	Fixture.add_card(engine, 1, 207, "hand", {"face_up": false})
	Fixture.add_card(engine, 1, 208, "deck", {"face_up": false})
	Fixture.add_card(engine, 1, 209, "operation_zone", {"face_up": false, "kind": "operation"})
	Fixture.add_card(engine, 1, 210, "operation_zone", {"face_up": true, "kind": "operation"})
	Fixture.add_card(engine, 1, 211, "graveyard", {"face_up": true})
	Fixture.add_card(engine, 1, 212, "battlefield", {})
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "hand", ["unit"])),
		[203],
		"own hand is selectable"
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "battlefield", ["unit"])),
		[200, 201],
		"unit kind includes Leaders as unit-like"
	)
	assert_eq(SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "battlefield", ["leader"])), [201])
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "battlefield", ["infrastructure"])), [202]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "battlefield", ["permanent"])),
		[200, 201, 202]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "battlefield", ["card"])), [200, 201, 202]
	)
	assert_eq(SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "processing_zone", ["card"])), [204])
	assert_eq(SelectorResolverScript.legal_cards(state, 0, _selector("any", "graveyard", ["card"])), [205, 211])
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, SelectorResolverScript.selector_from_legacy_scope("own_processed")
		),
		[204]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, SelectorResolverScript.selector_from_legacy_scope("opponent_graveyard_card")
		),
		[211]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, SelectorResolverScript.selector_from_legacy_scope("own_operation")
		),
		[206]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, SelectorResolverScript.selector_from_legacy_scope("opponent_operation")
		),
		[209, 210],
		"legacy opponent_operation selects set Operations opaquely"
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, SelectorResolverScript.selector_from_legacy_scope("any_permanent")
		),
		[200, 201, 202, 212]
	)
	var self_legacy: Dictionary = SelectorResolverScript.selector_from_legacy_scope("self")
	assert_eq(SelectorResolverScript.legal_cards(state, 0, self_legacy, {"source_instance_id": 200}), [200])


func test_all_launch_filters_match_current_values_and_state() -> void:
	var engine = Fixture.new_engine(2)
	var state = engine.state
	state.turn_number = 5
	state.players[0]["debt"] = 2
	state.players[0]["counters"] = {"leverage": 3}
	state.players[1]["debt"] = 1
	Fixture.add_card(
		engine,
		0,
		300,
		"battlefield",
		{
			"power": 5,
			"base_power": 1,
			"toughness": 4,
			"base_toughness": 1,
			"counters": {"+1/+1": 2},
			"statuses": {"pinned": true},
			"keywords": ["muster"],
			"abilities": [{"kind": "static", "keyword": "warrant"}],
			"factions": ["industry"],
			"subtypes": ["official"],
			"traits": ["clerk"],
			"ready": true,
			"committed": false,
			"summoning_sick": false,
			"entered_turn": 5
		}
	)
	Fixture.add_card(engine, 0, 301, "battlefield", {"ready": false, "committed": true})
	Fixture.add_card(engine, 0, 302, "battlefield", {"summoning_sick": true, "entered_turn_number": 5})
	Fixture.add_card(engine, 0, 303, "battlefield", {"is_token": true})
	Fixture.add_card(engine, 0, 304, "battlefield", {"ready": true, "committed": false})
	Fixture.add_card(engine, 0, 305, "battlefield", {"kind": "leader", "power": 3, "toughness": 3, "pinned": true})
	Fixture.add_card(engine, 1, 310, "battlefield", {})
	var fallback_card := Fixture.add_card(engine, 0, 311, "battlefield", {"base_power": 1, "base_toughness": 1})
	fallback_card.erase("power")
	fallback_card.erase("toughness")
	fallback_card["counters"] = {"+1/+1": 2}
	assert_true(_card_matches_filter(state, 0, 301, {"id": "power_lte", "n": 1}))
	assert_false(
		_card_matches_filter(state, 0, 300, {"id": "power_lte", "n": 1}),
		"power_lte uses effective power, not base power"
	)
	assert_true(_card_matches_filter(state, 0, 300, {"id": "power_lte", "n": 5}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "power_gte", "n": 5}))
	assert_false(_card_matches_filter(state, 0, 301, {"id": "power_gte", "n": 2}))
	assert_true(_card_matches_filter(state, 0, 301, {"id": "toughness_lte", "n": 1}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "toughness_lte", "n": 1}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "toughness_gte", "n": 4}))
	assert_true(
		_card_matches_filter(state, 0, 311, {"id": "power_gte", "n": 3}), "power falls back to base + +1/+1 counters"
	)
	assert_true(
		_card_matches_filter(state, 0, 311, {"id": "toughness_gte", "n": 3}),
		"toughness falls back to base + +1/+1 counters"
	)
	assert_true(_card_matches_filter(state, 0, 300, {"id": "has_counter", "counter": "+1/+1", "n": 2}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "has_counter", "params": {"counter": "+1/+1", "n": 2}}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "has_counter", "counter": "+1/+1", "n": 3}))
	assert_false(_card_matches_filter(state, 0, 301, {"id": "has_counter", "counter": "+1/+1", "n": 1}))
	assert_true(
		_card_matches_filter(
			state, 0, 300, {"id": "player_counter_gte", "player": "controller", "counter": "debt", "n": 2}
		)
	)
	assert_false(
		_card_matches_filter(
			state, 0, 310, {"id": "player_counter_gte", "player": "controller", "counter": "debt", "n": 2}
		)
	)
	assert_true(
		SelectorPredicatesScript.filter_passes(
			state,
			0,
			{"kind": "player", "seat": 0},
			{"id": "player_counter_gte", "player": "controller", "counter": "leverage", "n": 3}
		)
	)
	assert_false(
		SelectorPredicatesScript.filter_passes(
			state,
			0,
			{"kind": "player", "seat": 1},
			{"id": "player_counter_gte", "player": "controller", "counter": "leverage", "n": 3}
		)
	)
	assert_false(
		SelectorPredicatesScript.filter_passes(
			state,
			0,
			{"kind": "player", "seat": 0},
			{"id": "player_counter_gte", "player": "controller", "counter": "ward", "n": 1}
		)
	)
	assert_true(
		SelectorPredicatesScript.filter_passes(
			state, 0, {"kind": "player", "seat": 0}, {"id": "has_counter", "counter": "leverage", "n": 3}
		)
	)
	assert_true(_card_matches_filter(state, 0, 300, {"id": "unit_count_gte", "n": 7}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "unit_count_gte", "n": 8}))
	assert_true(
		SelectorPredicatesScript.filter_passes(
			state, 0, {"kind": "player", "seat": 0}, {"id": "unit_count_gte", "n": 7}
		)
	)
	assert_true(_card_matches_filter(state, 0, 303, {"id": "is_token"}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "is_token"}))
	assert_true(_card_matches_filter(state, 0, 304, {"id": "is_ready"}))
	assert_false(_card_matches_filter(state, 0, 301, {"id": "is_ready"}))
	assert_true(_card_matches_filter(state, 0, 301, {"id": "is_committed"}))
	assert_false(_card_matches_filter(state, 0, 304, {"id": "is_committed"}))
	assert_true(_card_matches_filter(state, 0, 302, {"id": "is_summoning_sick"}))
	assert_false(_card_matches_filter(state, 0, 304, {"id": "is_summoning_sick"}))
	state.deferred_combat = {
		"type": "combat",
		"declarations": [{"instance_id": 304, "target_seat": 1}],
		"blockers": [{"blocker_instance_id": 303, "attacker_instance_id": 304}],
	}
	assert_true(_card_matches_filter(state, 0, 304, {"id": "is_attacking"}))
	assert_false(_card_matches_filter(state, 0, 303, {"id": "is_attacking"}))
	assert_true(_card_matches_filter(state, 0, 303, {"id": "is_blocking"}))
	assert_false(_card_matches_filter(state, 0, 304, {"id": "is_blocking"}))
	state.deferred_combat = {}
	state.pending_decision = {
		"type": "combat",
		"step": "blocks",
		"declarations": [{"instance_id": 304, "target_seat": 1}],
		"blockers": [{"blocker_instance_id": 303, "attacker_instance_id": 304}],
	}
	assert_true(_card_matches_filter(state, 0, 304, {"id": "is_attacking"}))
	assert_true(_card_matches_filter(state, 0, 303, {"id": "is_blocking"}))
	state.pending_decision = {}
	assert_true(_card_matches_filter(state, 0, 300, {"id": "has_status", "status": "pinned"}))
	assert_true(_card_matches_filter(state, 0, 305, {"id": "has_status", "status": "pinned"}))
	assert_false(_card_matches_filter(state, 0, 304, {"id": "has_status", "status": "pinned"}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "has_status", "status": "marked"}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "has_keyword", "keyword": "muster"}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "has_keyword", "keyword": "warrant"}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "has_keyword", "keyword": "vigil"}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "entered_this_turn"}))
	assert_true(_card_matches_filter(state, 0, 302, {"id": "entered_this_turn"}))
	assert_false(_card_matches_filter(state, 0, 304, {"id": "entered_this_turn"}))
	assert_true(_card_matches_filter(state, 0, 304, {"id": "entered_this_turn"}, {"entered_this_turn_ids": [304]}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "faction_any", "factions": ["military", "industry"]}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "faction_any", "factions": ["military"]}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "faction_any", "params": {"factions": ["industry"]}}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "subtype_any", "subtypes": ["official"]}))
	assert_true(_card_matches_filter(state, 0, 300, {"id": "subtype_any", "traits": ["clerk"]}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "subtype_any", "subtypes": ["veteran"]}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "other"}, {"source_instance_id": 300}))
	assert_true(_card_matches_filter(state, 0, 301, {"id": "other"}, {"source_instance_id": 300}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "cost_lte", "n": 99}))
	assert_false(_card_matches_filter(state, 0, 300, {"id": "unknown_filter"}))
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("friendly", "battlefield", ["unit"], [{"id": "is_token"}])
		),
		[303]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(
			state, 0, _selector("friendly", "battlefield", ["unit"], [{"id": "power_lte", "n": 1}])
		),
		[301, 302, 303, 304]
	)
	assert_eq(
		SelectorResolverScript.legal_players(
			state,
			0,
			_player_selector("any", [{"id": "player_counter_gte", "player": "controller", "counter": "debt", "n": 2}])
		),
		[0]
	)
	assert_eq(
		SelectorResolverScript.legal_players(state, 0, _player_selector("any", [{"id": "unit_count_gte", "n": 7}])), [0]
	)


func test_hidden_zone_fails_closed() -> void:
	var engine = Fixture.new_engine(2)
	var state = engine.state
	Fixture.add_card(engine, 1, 400, "hand", {"face_up": false, "card_id": "SECRET_HAND", "power": 0})
	Fixture.add_card(engine, 1, 401, "deck", {"face_up": false, "card_id": "SECRET_DECK"})
	Fixture.add_card(engine, 1, 402, "operation_zone", {"face_up": false, "kind": "operation", "card_id": "SECRET_OP"})
	Fixture.add_card(engine, 1, 406, "operation_zone", {"face_up": true, "kind": "operation"})
	Fixture.add_card(engine, 0, 403, "hand", {"face_up": false})
	Fixture.add_card(engine, 1, 404, "graveyard", {"face_up": true})
	Fixture.add_card(engine, 1, 405, "battlefield", {})
	var enemy_hand := _selector("opposing", "hand", ["unit"])
	assert_true(SelectorResolverScript.selector_requests_hidden_zone(enemy_hand))
	assert_eq(SelectorResolverScript.legal_cards(state, 0, enemy_hand), [])
	var hidden_count := SelectorResolverScript.count_result(state, 0, enemy_hand)
	assert_false(bool(hidden_count.get("ok", true)))
	assert_eq(str(hidden_count.get("error", "")), "HIDDEN_ZONE")
	assert_eq(int(hidden_count.get("count", -1)), 0)
	assert_eq(SelectorResolverScript.count_matching(state, 0, enemy_hand), 0)
	var hidden_slot := SelectorResolverScript.resolve_slot(state, 0, enemy_hand)
	assert_false(bool(hidden_slot.get("ok", true)))
	assert_eq(str(hidden_slot.get("error", "")), "HIDDEN_ZONE")
	assert_true(bool(hidden_slot.get("hidden_blocked", false)))
	assert_false(bool(SelectorResolverScript.validate_selection(state, 0, enemy_hand, [400]).get("ok", true)))
	var any_hand := _selector("any", "hand", ["unit"])
	assert_true(SelectorResolverScript.selector_requests_hidden_zone(any_hand))
	assert_eq(SelectorResolverScript.legal_cards(state, 0, any_hand), [])
	assert_false(SelectorResolverScript.selector_requests_hidden_zone(_selector("friendly", "hand", ["unit"])))
	assert_eq(SelectorResolverScript.legal_cards(state, 0, _selector("friendly", "hand", ["unit"])), [403])
	for zone in ["deck", "hand"]:
		for controller in ["friendly", "opposing", "any"]:
			var hidden_selector := _selector(controller, zone, ["card"])
			if zone == "deck" or controller != "friendly":
				assert_true(
					SelectorResolverScript.selector_requests_hidden_zone(hidden_selector),
					"hidden selector %s %s" % [controller, zone]
				)
				assert_eq(SelectorResolverScript.legal_cards(state, 0, hidden_selector), [])
	var opposing_ops := _selector("opposing", "operation_zone", ["card"])
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, opposing_ops),
		[402, 406],
		"legacy opaque Operation targeting stays available without reading identity"
	)
	var hidden_ops_count := SelectorResolverScript.count_result(state, 0, opposing_ops)
	assert_false(bool(hidden_ops_count.get("ok", true)))
	assert_eq(str(hidden_ops_count.get("error", "")), "HIDDEN_ZONE")
	var filtered_ops := _selector(
		"opposing", "operation_zone", ["card"], [{"id": "faction_any", "factions": ["industry"]}]
	)
	assert_eq(
		SelectorResolverScript.legal_cards(state, 0, filtered_ops),
		[406],
		"filters never read face-down opponent Operation identity"
	)
	assert_false(bool(SelectorResolverScript.validate_selection(state, 0, filtered_ops, [402]).get("ok", true)))
	assert_false(SelectorResolverScript.selector_requests_hidden_zone(opposing_ops))
	assert_eq(SelectorResolverScript.legal_cards(state, 0, _selector("any", "battlefield", ["card"])), [405])
	assert_eq(SelectorResolverScript.legal_cards(state, 0, _selector("opposing", "graveyard", ["card"])), [404])
	assert_true(
		bool(
			(
				SelectorResolverScript
				. validate_selection(state, 0, _selector("opposing", "battlefield", ["card"]), [405])
				. get("ok", false)
			)
		)
	)
	var hidden_expr := {
		"op": "gte",
		"left": {"op": "count", "selector": enemy_hand},
		"right": 0,
	}
	assert_false(bool(ExpressionEvaluatorScript.evaluate_result(state, 0, hidden_expr).get("ok", true)))
	assert_false(ExpressionEvaluatorScript.evaluate_condition(state, 0, hidden_expr))
	var hidden_op_count_expr := {"op": "gte", "left": {"op": "count", "selector": opposing_ops}, "right": 0}
	assert_false(
		bool(ExpressionEvaluatorScript.evaluate_result(state, 0, hidden_op_count_expr).get("ok", true)),
		"counts fail closed over opponent face-down Operation zones"
	)
	assert_false(ExpressionEvaluatorScript.evaluate_condition(state, 0, hidden_op_count_expr))
	var not_hidden_expr := {"op": "not", "arg": hidden_expr}
	assert_false(
		ExpressionEvaluatorScript.evaluate_condition(state, 0, not_hidden_expr),
		"not must not turn an invalid hidden-zone expression true"
	)


func test_named_selectors_multi_target_and_validity_timing() -> void:
	var engine = Fixture.new_engine(2)
	var state = engine.state
	Fixture.add_card(engine, 0, 500, "battlefield", {})
	Fixture.add_card(engine, 0, 501, "battlefield", {})
	Fixture.add_card(engine, 1, 502, "battlefield", {})
	Fixture.add_card(engine, 1, 503, "battlefield", {})
	var selectors := {
		"enemy": {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"], "count": 2, "min": 1},
		"allies": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"], "all": true, "min": 1},
		"optional_enemy":
		{"controller": "opposing", "zone": "battlefield", "kinds": ["unit"], "count": 1, "optional": true},
	}
	var ability := {"selectors": selectors}
	var resolved := SelectorResolverScript.resolve_ability_selectors(state, 0, ability, {}, {"enemy": [503, 502]})
	assert_true(bool(resolved.get("ok", false)), str(resolved.get("errors", [])))
	var slots: Dictionary = resolved.get("slots", {})
	assert_eq(slots["enemy"]["selected_ids"], [502, 503], "selection is canonicalized to option order")
	assert_eq(slots["enemy"]["count"], 2)
	assert_eq(slots["allies"]["selected_ids"] as Array, [500, 501], "all selector resolves all options")
	assert_true(bool(slots["optional_enemy"].get("needs_selection", false)))
	var enemy_selector: Dictionary = selectors["enemy"]
	var valid := SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502, 503])
	assert_true(bool(valid.get("ok", false)))
	assert_eq(valid.get("ids", []), [502, 503])
	assert_eq(valid.get("items", []), [{"kind": "card", "instance_id": 502}, {"kind": "card", "instance_id": 503}])
	assert_true(
		SelectorResolverScript.validate_selection(state, 0, enemy_selector, [{"instance_id": 502}]).get("ok", false)
	)
	assert_false(SelectorResolverScript.validate_selection(state, 0, enemy_selector, []).get("ok", true))
	assert_false(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502, 502]).get("ok", true))
	assert_false(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502, 999]).get("ok", true))
	assert_false(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502, 503, 500]).get("ok", true))
	var optional_selector: Dictionary = selectors["optional_enemy"]
	assert_true(SelectorResolverScript.validate_selection(state, 0, optional_selector, []).get("ok", false))
	assert_true(SelectorResolverScript.validate_selection(state, 0, optional_selector, [502]).get("ok", false))
	assert_false(SelectorResolverScript.validate_selection(state, 0, optional_selector, [502, 503]).get("ok", true))
	var single_selector := {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"], "count": 1, "min": 1}
	var needs_choice := SelectorResolverScript.resolve_slot(state, 0, single_selector)
	assert_true(bool(needs_choice.get("ok", false)))
	assert_true(bool(needs_choice.get("needs_selection", false)))
	assert_false(bool(needs_choice.get("resolved", false)))
	assert_true(
		bool(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502, 503]).get("ok", false)),
		"selected target is valid before the card leaves play"
	)
	state.card_instances["503"]["zone"] = "graveyard"
	var auto_single := SelectorResolverScript.resolve_slot(state, 0, single_selector)
	assert_true(bool(auto_single.get("ok", false)))
	assert_true(bool(auto_single.get("resolved", false)))
	assert_eq(auto_single.get("selected_ids", []), [502])
	assert_false(
		bool(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502, 503]).get("ok", true)),
		"stale selected target is rejected at resolution"
	)
	var stale_resolve := SelectorResolverScript.resolve_slot(state, 0, enemy_selector, {}, [502, 503])
	assert_false(bool(stale_resolve.get("ok", true)))
	assert_eq(str(stale_resolve.get("error", "")), "INVALID_SELECTION")
	assert_true(bool(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502]).get("ok", false)))
	state.card_instances["502"]["zone"] = "operation_zone"
	state.card_instances["502"]["face_up"] = false
	assert_false(bool(SelectorResolverScript.validate_selection(state, 0, enemy_selector, [502]).get("ok", true)))
	var no_targets := SelectorResolverScript.resolve_slot(state, 0, enemy_selector)
	assert_false(bool(no_targets.get("ok", true)))
	assert_eq(str(no_targets.get("error", "")), "NO_LEGAL_TARGET")
	var invalid_named := SelectorResolverScript.resolve_named_selectors(state, 0, {"bad": "not-a-selector"})
	assert_false(bool(invalid_named.get("ok", true)))
	assert_eq(str((invalid_named.get("errors", [])[0] as Dictionary).get("error", "")), "INVALID_SELECTOR")


func test_effect_targeting_static_and_legal_actions_share_resolver() -> void:
	var engine = Fixture.new_engine(2)
	var state = engine.state
	Fixture.add_card(engine, 1, 600, "battlefield", {"power": 2, "toughness": 2})
	Fixture.add_card(engine, 1, 601, "battlefield", {"power": 3, "toughness": 3})
	Fixture.add_card(engine, 1, 602, "battlefield", {"power": 1, "toughness": 1})
	Fixture.add_card(engine, 0, 603, "battlefield", {"power": 2, "toughness": 2})
	Fixture.add_card(engine, 0, 604, "battlefield", {"power": 1, "toughness": 1})
	Fixture.add_card(engine, 0, 605, "battlefield", {"power": 2, "toughness": 2})
	var restrictions := [{"id": "power_lte", "params": {"n": 2}}]
	var effects := [
		{"op": "deal_damage", "amount": 1, "target": {"scope": "opposing_unit", "restrictions": restrictions}}
	]
	Fixture.add_card(
		engine, 0, 610, "hand", {"kind": "directive", "face_up": false, "card_id": "dir_filter", "effects": effects}
	)
	assert_true(
		(
			engine
			. submit_action({"action_id": int(state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}})
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action({"action_id": int(state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}})
			. get("ok", false)
		)
	)
	var expected_selector := SelectorResolverScript.selector_from_legacy_scope("opposing_unit", restrictions)
	var expected: Array = SelectorResolverScript.legal_cards(state, 0, expected_selector)
	assert_eq(expected, [600, 602])
	assert_eq(EffectTargetingScript.get_legal_card_targets(engine, 0, "opposing_unit", restrictions), expected)
	for raw_iid in [600, 601, 602]:
		var iid := int(raw_iid)
		assert_eq(
			EffectTargetingScript.is_valid_card_target(engine, 0, iid, "opposing_unit", restrictions, {}),
			SelectorResolverScript.is_legal_card(state, 0, iid, expected_selector),
			"effect target validity parity for %d" % iid
		)
	var target_options := EffectTargetingScript.target_options_for_effects(engine, 0, effects)
	var option_ids: Array = []
	for raw_option in target_options:
		var option: Array = raw_option
		if not option.is_empty() and option[0] is Dictionary:
			option_ids.append(int((option[0] as Dictionary).get("instance_id", -1)))
	assert_eq(option_ids, expected)
	var legal_actions: Array = LegalActionsScript.list_legal_actions(engine)
	var action_target_ids: Array = []
	for raw_action in legal_actions:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		if (
			str(action.get("type", "")) == "play_directive"
			and int((action.get("payload", {}) as Dictionary).get("instance_id", -1)) == 610
		):
			var targets: Array = (action.get("payload", {}) as Dictionary).get("targets", [])
			if not targets.is_empty() and targets[0] is Dictionary:
				action_target_ids.append(int((targets[0] as Dictionary).get("instance_id", -1)))
	assert_eq(action_target_ids, expected, "legal action target options use the shared resolver")
	for raw_target in state.card_instances.values():
		if not (raw_target is Dictionary):
			continue
		var target_card: Dictionary = raw_target
		if str(target_card.get("zone", "")) != "battlefield":
			continue
		for case in [
			{"scope": "friendly_unit", "restrictions": []},
			{"scope": "friendly_unit", "restrictions": [{"id": "power_gte", "params": {"n": 2}}]},
			{"scope": "opposing_unit", "restrictions": [{"id": "power_lte", "params": {"n": 1}}]},
			{"scope": "any_unit", "restrictions": []},
			{"scope": "self", "restrictions": []},
			{"scope": "friendly_unit", "restrictions": ["other"]}
		]:
			var case_dict: Dictionary = case
			var scope := str(case_dict["scope"])
			var case_restrictions: Array = case_dict["restrictions"]
			var selector := SelectorResolverScript.selector_from_legacy_scope(scope, case_restrictions)
			var resolver_matches := SelectorResolverScript.matches_card_selector(
				state, 0, target_card, selector, {"source_instance_id": 605}
			)
			var static_matches := StatEffectsScript.scope_matches_static(
				state, 0, {"instance_id": 605, "controller_seat": 0}, target_card, scope, case_restrictions
			)
			assert_eq(
				static_matches,
				resolver_matches,
				"static scope matching parity for iid %s scope %s" % [str(target_card.get("instance_id", "")), scope]
			)
	var legal_combat_targets: Array = LegalActionsScript._legal_targets(state, 0)
	assert_eq(
		legal_combat_targets,
		SelectorResolverScript.legal_players(
			state, 0, {"controller": "opposing", "zone": "player", "kinds": ["player"]}
		)
	)
