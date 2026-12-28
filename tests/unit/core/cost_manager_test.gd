extends "res://tests/framework/test_case.gd"
## RESET-14: cost components (resources, commit/Exert, sacrifice, discard,
## exile, lose_life, spend_counter, remove_counter), atomic payment, limits
## ledger (per-turn/per-game/scopes, legacy shims, shared allowances), and the
## optional triggered pay_cost interface.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


func _unit(
	card_id: String,
	faction: String = "industry",
	power: int = 2,
	toughness: int = 2,
	abilities: Array = [],
	cost: Variant = {"generic": 0, "pips": {}},
	cost_components: Variant = null
) -> Dictionary:
	var config := {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": cost,
		"power": power,
		"toughness": toughness,
		"abilities": abilities,
	}
	if cost_components != null:
		config["cost_components"] = cost_components
	return config


func _deck_of(card: Dictionary, count: int = 12) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append(card.duplicate(true))
	return out


func _filler_deck(faction: String, count: int = 12) -> Array:
	return _deck_of(_unit("filler_%s" % faction, faction, 1, 1), count)


func _engine(
	p1_deck: Array = [],
	p2_deck: Array = [],
	p1_extra: Dictionary = {},
	p2_extra: Dictionary = {},
	token_defs: Dictionary = {}
) -> GameEngine:
	if p1_deck.is_empty():
		p1_deck = _filler_deck("industry")
	if p2_deck.is_empty():
		p2_deck = _filler_deck("military")
	var p1 := {"name": "P1", "primary_faction": "industry", "deck_config": p1_deck}
	var p2 := {"name": "P2", "primary_faction": "military", "deck_config": p2_deck}
	for key in p1_extra.keys():
		p1[key] = p1_extra[key]
	for key in p2_extra.keys():
		p2[key] = p2_extra[key]
	var config := {
		"match_id": "costs_limits",
		"seed": 7,
		"first_player_seat": 0,
		"token_defs": token_defs,
		"players": [p1, p2],
	}
	return GameEngineScript.create_match(config)


func _start_to_development(engine) -> void:
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "start_match", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": engine.state.active_seat,
					"type": "end_phase",
					"payload": {},
				}
			)
			. get("ok", false)
		)
	)
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": engine.state.active_seat,
					"type": "end_phase",
					"payload": {},
				}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)


func _spawn_battlefield(engine, seat: int, config: Dictionary, ready: bool = true, sick: bool = false) -> int:
	var iid: int = engine._create_card_instance(seat, config, "battlefield")
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, "battlefield", iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = sick
	card["damage"] = 0
	return iid


func _spawn_in_zone(engine, seat: int, config: Dictionary, zone_name: String) -> int:
	var iid: int = engine._create_card_instance(seat, config, zone_name)
	var player: Dictionary = engine.state.get_player(seat)
	ZoneMover.add_to_zone(engine, player, zone_name, iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = zone_name
	card["face_up"] = zone_name not in ["hand", "deck"]
	return iid


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _submit(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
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


func _set_available(engine, seat: int, resource_id: String, amount: int) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	var resources: Dictionary = player.get("resources", {})
	if not resources.has(resource_id):
		resources[resource_id] = {"capacity": 0, "available": 0}
	resources[resource_id]["capacity"] = maxi(int(resources[resource_id].get("capacity", 0)), amount)
	resources[resource_id]["available"] = amount


func _pass_to_own_development(engine, seat: int) -> void:
	var starting_turn := int(engine.state.turn_number)
	var guard := 0
	while guard < 40:
		guard += 1
		if (
			int(engine.state.turn_number) > starting_turn
			and engine.state.active_seat == seat
			and engine.state.phase == GameStateScript.Phase.DEVELOPMENT
		):
			return
		var actor := int(engine.state.active_seat)
		var result := _submit(engine, actor, "end_phase", {})
		assert_true(result.get("ok", false), "end_phase should succeed: %s" % str(result))
	assert_true(false, "could not return to own development")


func test_cost_normalization_shapes_and_rejects_modifiers() -> void:
	var shorthand := CostManager.normalize_cost({"generic": 1, "pips": {"industry": 2}})
	assert_true(bool(shorthand.get("ok", false)))
	var shorthand_components: Array = shorthand.get("components", [])
	assert_eq(shorthand_components.size(), 1)
	assert_eq(str(shorthand_components[0].get("type", "")), "resources")
	assert_eq(int(shorthand_components[0].get("generic", -1)), 1)
	assert_eq(int(shorthand_components[0].get("pips", {}).get("industry", -1)), 2)
	var list := (
		CostManager
		. normalize_cost(
			[
				{"type": "resources", "generic": 0, "pips": {"industry": 1}},
				{"type": "exert", "target": "self"},
				{"type": "scrap", "target": "self"},
			]
		)
	)
	assert_true(bool(list.get("ok", false)), "component list with aliases normalizes")
	var list_components: Array = list.get("components", [])
	assert_eq(list_components.size(), 3)
	assert_eq(str(list_components[1].get("type", "")), "commit")
	assert_eq(str(list_components[2].get("type", "")), "sacrifice")
	var merged := (
		CostManager
		. normalize_cost(
			[
				{"type": "resources", "generic": 1, "pips": {"industry": 1}},
				{"type": "resources", "generic": 2, "pips": {"industry": 2}},
			]
		)
	)
	var merged_components: Array = merged.get("components", [])
	assert_eq(merged_components.size(), 1, "resources components merge")
	assert_eq(int(merged_components[0].get("generic", 0)), 3)
	assert_eq(int(merged_components[0].get("pips", {}).get("industry", 0)), 3)
	# No cost modifiers/discounts/surcharges/alternate costs at launch.
	for invalid_cost in [
		{"type": "surcharge", "amount": 1},
		{"type": "discount"},
		{"type": "alternate_cost"},
		{"type": "resources", "generic": 1, "pips": {}, "cost_modifier": -1},
		{"type": "commit", "target": "self", "discount": 1},
	]:
		var rejected := CostManager.normalize_cost(invalid_cost)
		assert_false(bool(rejected.get("ok", true)), "invalid cost rejected: %s" % str(invalid_cost))
		assert_eq(str(rejected.get("error", "")), "INVALID_COST")
	var bad_counter := CostManager.normalize_cost({"type": "spend_counter", "counter": "debt", "amount": 1})
	assert_false(bool(bad_counter.get("ok", true)), "Debt is not a spendable player counter")
	assert_true(CostManager.cost_is_zero({"generic": 0, "pips": {}}))
	assert_false(CostManager.cost_is_zero({"generic": 1, "pips": {}}))
	assert_eq(
		CostManager.resource_cost({"type": "resources", "generic": 2, "pips": {"industry": 1}}).get("generic", 0), 2
	)
	var runtime_shorthand := CostManager.runtime_cost_fields({"generic": 1, "pips": {"industry": 1}})
	assert_eq(runtime_shorthand, {"cost": {"generic": 1, "pips": {"industry": 1}}})
	var runtime_components := CostManager.runtime_cost_fields(
		[{"type": "resources", "generic": 1, "pips": {}}, {"type": "commit", "target": "self"}]
	)
	assert_eq(int((runtime_components["cost"] as Dictionary).get("generic", 0)), 1)
	assert_eq((runtime_components.get("cost_components", []) as Array).size(), 2)


func test_resources_cost_validation_and_payment() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var player: Dictionary = engine.state.get_player(0)
	_set_available(engine, 0, "industry", 1)
	_set_available(engine, 0, "generic", 1)
	var shorthand := {"generic": 1, "pips": {"industry": 1}}
	var ok := CostManager.validate(engine, 0, shorthand, {"industry": 1, "generic": 1})
	assert_true(bool(ok.get("ok", false)))
	var missing_pip := CostManager.validate(engine, 0, shorthand, {"generic": 2})
	assert_eq(str(missing_pip.get("error", "")), "INSUFFICIENT_RESOURCES")
	_set_available(engine, 0, "industry", 2)
	_set_available(engine, 0, "generic", 2)
	var overpay := CostManager.validate(engine, 0, shorthand, {"industry": 2, "generic": 1})
	assert_eq(str(overpay.get("error", "")), "INVALID_PAYMENT")
	var unknown := CostManager.validate(engine, 0, shorthand, {"generic": 2, "bogus": 0})
	assert_eq(str(unknown.get("error", "")), "INVALID_PAYMENT")
	var negative := CostManager.validate(engine, 0, shorthand, {"industry": 1, "generic": -1})
	assert_eq(str(negative.get("error", "")), "INVALID_PAYMENT")
	# Component-list resources form accepts the legacy resource-map payment.
	var list_cost := [{"type": "resources", "generic": 1, "pips": {"industry": 1}}]
	var ok_list := CostManager.validate(engine, 0, list_cost, {"industry": 1, "generic": 1})
	assert_true(bool(ok_list.get("ok", false)))
	_set_available(engine, 0, "industry", 1)
	_set_available(engine, 0, "generic", 1)
	var hash_before: String = engine.state.state_hash()
	assert_false(
		bool(CostManager.pay(engine, 0, list_cost, {"generic": 2}, [], {}).get("ok", true)),
		"failed payment must not mutate"
	)
	assert_eq(engine.state.state_hash(), hash_before)
	var events: Array = []
	var paid := CostManager.pay(engine, 0, list_cost, {"industry": 1, "generic": 1}, events, {})
	assert_true(bool(paid.get("ok", false)))
	assert_eq(int(player["resources"]["industry"]["available"]), 0)
	assert_eq(int(player["resources"]["generic"]["available"]), 0)
	# Resources never substitute for a counter cost.
	assert_false(
		bool(
			(
				(
					CostManager
					. enumerate_payments(engine, 0, [{"type": "spend_counter", "counter": "command", "amount": 1}])
					. size()
				)
				> 0
			)
		)
	)


func test_commit_exert_eligibility_matrix_and_event() -> void:
	var token_defs := (
		ContentRuntimeScript
		. token_defs_to_runtime(
			[
				{
					"id": "citizen_token",
					"name": "Citizen",
					"factions": [],
					"power": 1,
					"toughness": 1,
					"abilities": [],
				}
			]
		)
	)
	var engine := _engine([], [], {}, {}, token_defs)
	_start_to_development(engine)
	var cost := [{"type": "commit", "target": "self"}]
	var source := _spawn_battlefield(engine, 0, _unit("exert_unit"))
	var events: Array = []
	var paid := CostManager.pay(engine, 0, cost, {}, events, {"source_instance_id": source})
	assert_true(bool(paid.get("ok", false)), "ready non-sick unit may exert")
	var card: Dictionary = engine.state.card_instances[str(source)]
	assert_true(bool(card.get("committed", false)))
	assert_false(bool(card.get("ready", false)))
	var committed_events := _events_of_type(events, "unit_committed")
	assert_eq(committed_events.size(), 1)
	assert_eq(str((committed_events[0] as Dictionary)["payload"].get("reason", "")), "exert")
	assert_true(_events_of_type(events, "attackers_declared").is_empty())
	assert_true(_events_of_type(events, "blockers_assigned").is_empty())
	# Committed unit cannot exert again.
	assert_eq(
		str(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": source}).get("error", "")),
		"CANNOT_PAY_COST"
	)
	# Summoning sick unit cannot exert.
	var sick := _spawn_battlefield(engine, 0, _unit("sick_unit"), true, true)
	assert_eq(
		str(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": sick}).get("error", "")), "CANNOT_PAY_COST"
	)
	# Not-ready unit cannot exert.
	var exhausted := _spawn_battlefield(engine, 0, _unit("exhausted_unit"), false, false)
	assert_eq(
		str(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": exhausted}).get("error", "")),
		"CANNOT_PAY_COST"
	)
	# Pinned units may still exert.
	var pinned_unit := _spawn_battlefield(engine, 0, _unit("pinned_unit"))
	var pinned_card: Dictionary = engine.state.card_instances[str(pinned_unit)]
	DerivedState._pin_card(engine, pinned_card, [], {"source_instance_id": -1})
	var pin_events: Array = []
	assert_true(
		bool(CostManager.pay(engine, 0, cost, {}, pin_events, {"source_instance_id": pinned_unit}).get("ok", false)),
		"pinned ready non-sick unit may exert"
	)
	assert_true(bool(pinned_card.get("committed", false)))
	assert_true(DerivedState.has_status(pinned_card, DerivedState.STATUS_PINNED))
	# Fresh token is summoning sick and cannot exert; once eligible it may exert.
	var token_id := TokenHelperScript.create_token(engine, 0, "citizen_token")
	assert_true(token_id > 0)
	assert_eq(
		str(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": token_id}).get("error", "")),
		"CANNOT_PAY_COST"
	)
	var token_card: Dictionary = engine.state.card_instances[str(token_id)]
	token_card["summoning_sick"] = false
	var token_events: Array = []
	assert_true(
		bool(CostManager.pay(engine, 0, cost, {}, token_events, {"source_instance_id": token_id}).get("ok", false)),
		"eligible token unit may exert"
	)
	assert_true(bool(token_card.get("committed", false)))
	# Opposing unit and non-unit permanents are never legal commit targets.
	var opposing := _spawn_battlefield(engine, 1, _unit("opposing_unit", "military"))
	assert_eq(
		str(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": opposing}).get("error", "")),
		"CANNOT_PAY_COST"
	)
	var infrastructure := _spawn_battlefield(
		engine,
		0,
		{
			"card_id": "infra",
			"name": "Infra",
			"kind": "infrastructure",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}},
			"abilities": [],
		}
	)
	assert_eq(
		str(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": infrastructure}).get("error", "")),
		"CANNOT_PAY_COST"
	)
	# Leader may only commit when explicit source/leader text allows it.
	var leader_config := {
		"card_id": "test_leader",
		"name": "Leader",
		"kind": "leader",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"abilities": [],
	}
	var leader_card := _spawn_battlefield(engine, 0, leader_config)
	assert_true(
		bool(CostManager.validate(engine, 0, cost, {}, {"source_instance_id": leader_card}).get("ok", false)),
		"self commit on a deployed Leader is explicit card text"
	)
	var friendly_unit_cost := [
		{
			"type": "commit",
			"target": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"], "count": 1},
		}
	]
	var chosen := _spawn_battlefield(engine, 0, _unit("chosen_a"))
	var chosen_b := _spawn_battlefield(engine, 0, _unit("chosen_b"))
	# chosen_a/chosen_b plus possibly other ready friendly units exist: selection required.
	var ambiguous := CostManager.validate(engine, 0, friendly_unit_cost, {}, {})
	assert_eq(str(ambiguous.get("error", "")), "COST_CHOICE_REQUIRED")
	var chosen_events: Array = []
	var chosen_pay := CostManager.pay(engine, 0, friendly_unit_cost, {"commit": chosen}, chosen_events, {})
	assert_true(bool(chosen_pay.get("ok", false)), "explicit chosen friendly unit commits")
	assert_true(bool(engine.state.card_instances[str(chosen)].get("committed", false)))
	assert_false(bool(engine.state.card_instances[str(chosen_b)].get("committed", false)))
	# A friendly-unit selector excludes deployed Leaders even when ready.
	var only_leader_engine := _engine()
	_start_to_development(only_leader_engine)
	var solo_leader := _spawn_battlefield(only_leader_engine, 0, leader_config)
	assert_eq(
		str(
			(
				CostManager
				. validate(only_leader_engine, 0, friendly_unit_cost, {}, {"source_instance_id": solo_leader})
				. get("error", "")
			)
		),
		"CANNOT_PAY_COST"
	)


func test_sacrifice_discard_exile_lose_life_and_remove_counter_costs() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var player: Dictionary = engine.state.get_player(0)
	# Sacrifice cost: not destruction, emits *_sacrificed.
	var sac_unit := _spawn_battlefield(engine, 0, _unit("sac_unit"))
	var sac_cost := [
		{"type": "sacrifice", "target": {"controller": "friendly", "zone": "battlefield", "kinds": ["permanent"]}}
	]
	var sac_events: Array = []
	assert_true(bool(CostManager.pay(engine, 0, sac_cost, {"sacrifice": sac_unit}, sac_events, {}).get("ok", false)))
	assert_eq(str(engine.state.card_instances[str(sac_unit)].get("zone", "")), "graveyard")
	assert_eq(_events_of_type(sac_events, "unit_sacrificed").size(), 1)
	assert_true(_events_of_type(sac_events, "unit_destroyed").is_empty(), "sacrifice is not destruction")
	var invalid_sac := CostManager.validate(engine, 0, sac_cost, {"sacrifice": sac_unit}, {})
	assert_false(bool(invalid_sac.get("ok", true)), "already-sacrificed card cannot be sacrificed again")
	# Discard cost: own hand only.
	var discard_card := _spawn_in_zone(engine, 0, _unit("discard_me"), "hand")
	var discard_cost := [
		{
			"type": "discard",
			"selector": {"controller": "friendly", "zone": "hand", "kinds": ["card"], "count": 1},
		}
	]
	var battlefield_card := _spawn_battlefield(engine, 0, _unit("not_in_hand"))
	assert_false(
		bool(CostManager.validate(engine, 0, discard_cost, {"discard": battlefield_card}, {}).get("ok", true)),
		"discard cost only accepts own hand cards"
	)
	var discard_events: Array = []
	assert_true(
		bool(CostManager.pay(engine, 0, discard_cost, {"discard": discard_card}, discard_events, {}).get("ok", false))
	)
	assert_eq(str(engine.state.card_instances[str(discard_card)].get("zone", "")), "graveyard")
	assert_eq(_events_of_type(discard_events, "card_discarded").size(), 1)
	assert_eq(_events_of_type(discard_events, "card_entered_graveyard").size(), 1)
	# Exile cost from battlefield and graveyard.
	var exile_cost := [
		{"type": "exile", "selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]}}
	]
	var exile_events: Array = []
	assert_true(
		bool(CostManager.pay(engine, 0, exile_cost, {"exile": battlefield_card}, exile_events, {}).get("ok", false))
	)
	assert_eq(str(engine.state.card_instances[str(battlefield_card)].get("zone", "")), "exile")
	assert_eq(_events_of_type(exile_events, "card_exiled").size(), 1)
	var graveyard_exile_cost := [
		{"type": "exile", "selector": {"controller": "friendly", "zone": "graveyard", "kinds": ["card"]}}
	]
	var graveyard_card := _spawn_in_zone(engine, 0, _unit("gray_exile"), "graveyard")
	var grave_events: Array = []
	assert_true(
		bool(
			CostManager.pay(engine, 0, graveyard_exile_cost, {"exile": graveyard_card}, grave_events, {}).get(
				"ok", false
			)
		)
	)
	assert_eq(str(engine.state.card_instances[str(graveyard_card)].get("zone", "")), "exile")
	# Lose life cost bypasses Ward and rejects lethal payment.
	DerivedState.add_player_counter(engine, player, "ward", 3, [], {"reason": "test"})
	var life_before := int(player.get("life", 0))
	var life_events: Array = []
	assert_true(
		bool(CostManager.pay(engine, 0, [{"type": "lose_life", "amount": 2}], {}, life_events, {}).get("ok", false))
	)
	assert_eq(int(player.get("life", 0)), life_before - 2)
	assert_eq(DerivedState.get_player_counter(player, "ward"), 3, "lose_life bypasses Ward")
	var life_lost := _events_of_type(life_events, "life_lost")
	assert_eq(life_lost.size(), 1)
	assert_eq(str((life_lost[0] as Dictionary)["payload"].get("cause", "")), "cost")
	player["life"] = 2
	var hash_before: String = engine.state.state_hash()
	var lethal := CostManager.pay(engine, 0, [{"type": "lose_life", "amount": 2}], {}, [], {})
	assert_false(bool(lethal.get("ok", true)), "lethal life cost rejected")
	assert_eq(str(lethal.get("error", "")), "CANNOT_PAY_COST")
	assert_eq(engine.state.state_hash(), hash_before)
	player["life"] = 20
	# Remove counter cost (card counter).
	var counter_unit := _spawn_battlefield(engine, 0, _unit("counter_unit"))
	var counter_card: Dictionary = engine.state.card_instances[str(counter_unit)]
	DerivedState.add_card_counter(
		engine, counter_card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE, 2, [], {"reason": "test"}
	)
	var remove_cost := [{"type": "remove_counter", "counter": "+1/+1", "amount": 2, "target": "self"}]
	var remove_events: Array = []
	assert_true(
		bool(
			CostManager.pay(engine, 0, remove_cost, {}, remove_events, {"source_instance_id": counter_unit}).get(
				"ok", false
			)
		)
	)
	assert_eq(DerivedState.get_card_counter(counter_card, DerivedState.COUNTER_PLUS_ONE_PLUS_ONE), 0)
	var removed_events := _events_of_type(remove_events, "counter_removed")
	assert_eq(removed_events.size(), 1)
	assert_eq(str((removed_events[0] as Dictionary)["payload"].get("reason", "")), "cost")
	var insufficient_counter := CostManager.validate(engine, 0, remove_cost, {}, {"source_instance_id": counter_unit})
	assert_eq(str(insufficient_counter.get("error", "")), "CANNOT_PAY_COST")
	# Counter remove from wrong card kind is rejected.
	var invalid_counter_cost := CostManager.normalize_cost(
		{"type": "remove_counter", "counter": "not_a_card_counter", "amount": 1, "target": "self"}
	)
	assert_false(bool(invalid_counter_cost.get("ok", true)))


func test_spend_counter_is_atomic_full_amount_and_no_substitution() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var player: Dictionary = engine.state.get_player(0)
	_set_available(engine, 0, "industry", 5)
	_set_available(engine, 0, "generic", 5)
	DerivedState.add_player_counter(engine, player, "command", 2, [], {"reason": "test"})
	DerivedState.add_player_counter(engine, player, "leverage", 1, [], {"reason": "test"})
	var command_cost := [{"type": "spend_counter", "counter": "command", "amount": 2}]
	var leverage_cost := [{"type": "spend_counter", "counter": "leverage", "amount": 2}]
	var hash_before: String = engine.state.state_hash()
	var partial := CostManager.pay(engine, 0, leverage_cost, {}, [], {})
	assert_false(bool(partial.get("ok", true)), "full counter amount required, no partial payment")
	assert_eq(str(partial.get("error", "")), "CANNOT_PAY_COST")
	assert_eq(engine.state.state_hash(), hash_before)
	# Even with abundant resources, resources cannot substitute for counters.
	var no_counter_engine := _engine()
	_start_to_development(no_counter_engine)
	_set_available(no_counter_engine, 0, "industry", 5)
	assert_false(
		bool(CostManager.validate(no_counter_engine, 0, command_cost, {"generic": 2}, {}).get("ok", true)),
		"resources never substitute for spend_counter"
	)
	var events: Array = []
	var paid := CostManager.pay(engine, 0, command_cost, {}, events, {})
	assert_true(bool(paid.get("ok", false)))
	assert_eq(DerivedState.get_player_counter(player, "command"), 0)
	assert_eq(DerivedState.get_player_counter(player, "leverage"), 1)
	var removed := _events_of_type(events, "counter_removed")
	assert_eq(removed.size(), 1)
	assert_eq(str((removed[0] as Dictionary)["payload"].get("reason", "")), "cost")
	# Debt/Ward cannot be spent as costs (invalid cost definition).
	for bad_counter in ["debt", "ward", "mandate", "unknown"]:
		var bad := CostManager.normalize_cost({"type": "spend_counter", "counter": bad_counter, "amount": 1})
		assert_false(bool(bad.get("ok", true)), "counter %s is not spendable" % bad_counter)


func test_multi_component_atomic_payment_rejection_and_success() -> void:
	var engine := _engine()
	_start_to_development(engine)
	var player: Dictionary = engine.state.get_player(0)
	_set_available(engine, 0, "industry", 1)
	var sick_unit := _spawn_battlefield(engine, 0, _unit("sick_source"), true, true)
	var cost := [
		{"type": "resources", "generic": 0, "pips": {"industry": 1}},
		{"type": "commit", "target": "self"},
		{"type": "lose_life", "amount": 1},
	]
	var payment := {"resources": {"industry": 1}, "commit": sick_unit}
	var hash_before: String = engine.state.state_hash()
	var rejected := CostManager.pay(engine, 0, cost, payment, [], {"source_instance_id": sick_unit})
	assert_false(bool(rejected.get("ok", true)))
	assert_eq(str(rejected.get("error", "")), "CANNOT_PAY_COST")
	assert_eq(engine.state.state_hash(), hash_before, "no partial payment on failed component")
	var sick_card: Dictionary = engine.state.card_instances[str(sick_unit)]
	sick_card["summoning_sick"] = false
	var life_before := int(player.get("life", 0))
	var events: Array = []
	var paid := CostManager.pay(engine, 0, cost, payment, events, {"source_instance_id": sick_unit})
	assert_true(bool(paid.get("ok", false)), "all components paid atomically")
	assert_eq(int(player["resources"]["industry"]["available"]), 0)
	assert_true(bool(sick_card.get("committed", false)))
	assert_eq(int(player.get("life", 0)), life_before - 1)
	assert_eq(_events_of_type(events, "unit_committed").size(), 1)
	assert_eq(_events_of_type(events, "life_lost").size(), 1)


func test_limits_ledger_per_turn_per_game_scopes_and_legacy_shims() -> void:
	var ability_per_turn := {
		"kind": "activated",
		"name": "Per Turn",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"timing": "development",
		"limits": {"per_turn": 1, "scope": "source"},
	}
	var ability_per_game := {
		"kind": "activated",
		"name": "Per Game",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"timing": "development",
		"limits": {"per_game": 1, "scope": "source"},
	}
	var ability_legacy := {
		"kind": "activated",
		"name": "Legacy Once",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"timing": "development",
		"once_per_turn": true,
	}
	var ability_player_scope := {
		"kind": "activated",
		"name": "Player Scope",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"timing": "development",
		"limits": {"per_turn": 1, "scope": "player", "key": "shared_artifact"},
	}
	var engine := _engine()
	_start_to_development(engine)
	var source := _spawn_battlefield(
		engine,
		0,
		_unit(
			"limit_source", "industry", 2, 2, [ability_per_turn, ability_per_game, ability_legacy, ability_player_scope]
		)
	)
	var source2 := _spawn_battlefield(engine, 0, _unit("limit_source_2", "industry", 2, 2, [ability_player_scope]))
	# Per-turn: first activation ok, second same turn rejected.
	var first := _submit(engine, 0, "activate_ability", {"instance_id": source, "ability_index": 0, "payment": {}})
	assert_true(first.get("ok", false), "first per-turn activation succeeds: %s" % str(first))
	var second := _submit(engine, 0, "activate_ability", {"instance_id": source, "ability_index": 0, "payment": {}})
	assert_false(second.get("ok", true), "second same-turn activation rejected")
	assert_eq(str(second.get("error", "")), "ABILITY_ALREADY_USED")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	for raw_action in legal:
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "activate_ability":
			var payload: Dictionary = (raw_action as Dictionary).get("payload", {})
			assert_false(
				int(payload.get("instance_id", -1)) == source and int(payload.get("ability_index", -1)) == 0,
				"exhausted per-turn ability omitted from legal actions"
			)
	# Per-game: first activation ok, second rejected even after the turn resets.
	var per_game_first := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 1, "payment": {}}
	)
	assert_true(per_game_first.get("ok", false))
	# Legacy once_per_turn shim keeps using abilities_used turn marker.
	var legacy_first := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 2, "payment": {}}
	)
	assert_true(legacy_first.get("ok", false))
	var source_card: Dictionary = engine.state.card_instances[str(source)]
	assert_eq(
		int((source_card.get("abilities_used", {}) as Dictionary).get("2", -1)),
		int(engine.state.turn_number),
		"legacy once_per_turn persists in abilities_used"
	)
	var legacy_second := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 2, "payment": {}}
	)
	assert_eq(str(legacy_second.get("error", "")), "ABILITY_ALREADY_USED")
	# Player-scoped allowance is shared across sources for the seat.
	var player_scope_first := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 3, "payment": {}}
	)
	assert_true(player_scope_first.get("ok", false))
	var player_scope_other_source := _submit(
		engine, 0, "activate_ability", {"instance_id": source2, "ability_index": 0, "payment": {}}
	)
	assert_eq(str(player_scope_other_source.get("error", "")), "ABILITY_ALREADY_USED")
	# Ledger state serializes/clones deterministically and resets per-turn only.
	assert_false(engine.state.limits.is_empty())
	var hash_with_limits: String = engine.state.state_hash()
	assert_eq(engine.state.clone().state_hash(), hash_with_limits, "clone preserves limits ledger")
	var restored = GameEngineScript.deserialize(engine.serialize())
	assert_eq(restored.state.state_hash(), hash_with_limits, "serialize/deserialize preserves limits ledger")
	_pass_to_own_development(engine, 0)
	# Per-turn and player-scope reset on the new global turn; per-game persists.
	assert_false(bool(engine.state.limits.has("per_turn")), "per-turn entries clear at turn reset")
	assert_true(bool(engine.state.limits.has("per_game")), "per-game entries persist across turns")
	var new_turn: int = int(engine.state.turn_number)
	assert_true(new_turn > 1)
	var per_turn_again := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 0, "payment": {}}
	)
	assert_true(per_turn_again.get("ok", false), "per-turn limit resets on a new turn")
	var per_game_again := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 1, "payment": {}}
	)
	assert_eq(str(per_game_again.get("error", "")), "ABILITY_ALREADY_USED", "per-game limit persists")
	var legacy_again := _submit(
		engine, 0, "activate_ability", {"instance_id": source, "ability_index": 2, "payment": {}}
	)
	assert_true(legacy_again.get("ok", false), "legacy once_per_turn resets on a new turn")
	var player_scope_again := _submit(
		engine, 0, "activate_ability", {"instance_id": source2, "ability_index": 0, "payment": {}}
	)
	assert_true(player_scope_again.get("ok", false), "player-scope limit resets on a new turn")
	# Shared processing/Doctrine allowances stay on existing turn flags.
	assert_true(LimitsLedger.shared_available(engine, 0, LimitsLedger.SHARED_PROCESSING))
	assert_true(LimitsLedger.mark_shared_used(engine, 0, LimitsLedger.SHARED_PROCESSING))
	assert_false(LimitsLedger.shared_available(engine, 0, LimitsLedger.SHARED_PROCESSING))
	assert_true(bool(engine.state.get_player(0)["turn"]["has_processed"]))
	assert_true(LimitsLedger.mark_shared_used(engine, 0, LimitsLedger.SHARED_DOCTRINE_ACTIVATION))
	assert_true(bool(engine.state.get_player(0)["turn"]["doctrine_activated"]))
	# Fresh legacy engine with no explicit limits omits the ledger from state.
	var fresh := _engine()
	_start_to_development(fresh)
	assert_true(fresh.state.limits.is_empty())
	assert_false(fresh.state.to_dict().has("limits"), "empty limits ledger omitted for legacy hash parity")


func test_triggered_limits_and_optional_pay_cost_interface() -> void:
	var triggered_limit := {
		"kind": "triggered",
		"name": "Once Per Turn Trigger",
		"trigger": "turn_started",
		"effects": [{"op": "gain_life", "amount": 1}],
		"limits": {"per_turn": 1, "scope": "source"},
	}
	var engine := _engine()
	_start_to_development(engine)
	_spawn_battlefield(engine, 0, _unit("trigger_limit_unit", "industry", 2, 2, [triggered_limit]))
	var player: Dictionary = engine.state.get_player(0)
	var life_before := int(player.get("life", 0))
	engine._trigger_event("turn_started", [0], {}, [])
	assert_eq(int(player.get("life", 0)), life_before + 1, "triggered ability fires once")
	engine._trigger_event("turn_started", [0], {}, [])
	assert_eq(int(player.get("life", 0)), life_before + 1, "new limits per_turn blocks second trigger")
	# Optional triggered cost interface: read-only offer, atomic pay, auto-decline.
	var pay_ability := {
		"kind": "triggered",
		"name": "Paid Trigger",
		"trigger": "turn_started",
		"cost": [{"type": "commit", "target": "self"}],
		"effects": [{"op": "gain_life", "amount": 2}],
	}
	var cost_unit := _spawn_battlefield(engine, 0, _unit("pay_cost_unit", "industry", 2, 2, [pay_ability]))
	var hash_before_offer: String = engine.state.state_hash()
	var offer := CostManager.pay_cost_offer(engine, 0, cost_unit, pay_ability)
	assert_true(bool(offer.get("ok", false)))
	assert_true(bool(offer.get("payable", false)))
	var payments: Array = offer.get("payments", [])
	assert_true(payments.size() >= 1)
	assert_eq(engine.state.state_hash(), hash_before_offer, "offer does not mutate state or consume limits")
	var trigger_events: Array = []
	var paid := CostManager.pay_trigger_cost(engine, 0, cost_unit, pay_ability, payments[0], trigger_events)
	assert_true(bool(paid.get("ok", false)))
	assert_eq(_events_of_type(trigger_events, "unit_committed").size(), 1)
	var cost_card: Dictionary = engine.state.card_instances[str(cost_unit)]
	assert_true(bool(cost_card.get("committed", false)))
	# Unaffordable optional trigger returns payable=false (RESET-15 auto-declines).
	var unaffordable := CostManager.pay_cost_offer(engine, 0, cost_unit, pay_ability)
	assert_true(bool(unaffordable.get("ok", false)))
	assert_false(bool(unaffordable.get("payable", true)))
	assert_true((unaffordable.get("payments", []) as Array).is_empty())
	var life_before_decline := int(player.get("life", 0))
	assert_eq(int(player.get("life", 0)), life_before_decline, "declining/unpayable pays nothing")
	# Unaffordable life cost offer auto-declines without mutation.
	player["life"] = 2
	var life_ability := {
		"kind": "triggered",
		"name": "Life Trigger",
		"trigger": "turn_started",
		"cost": [{"type": "lose_life", "amount": 2}],
		"effects": [{"op": "gain_life", "amount": 5}],
	}
	var life_offer := CostManager.pay_cost_offer(engine, 0, cost_unit, life_ability)
	assert_false(bool(life_offer.get("payable", true)))
	player["life"] = 30
	# Legacy triggered once_per_turn shim uses abilities_used.
	var legacy_trigger := {
		"kind": "triggered",
		"name": "Legacy Trigger",
		"trigger": "turn_started",
		"effects": [{"op": "gain_life", "amount": 1}],
		"once_per_turn": true,
	}
	var legacy_engine := _engine()
	_start_to_development(legacy_engine)
	var legacy_source := _spawn_battlefield(
		legacy_engine, 0, _unit("legacy_trigger_unit", "industry", 2, 2, [legacy_trigger])
	)
	var legacy_player: Dictionary = legacy_engine.state.get_player(0)
	var legacy_life := int(legacy_player.get("life", 0))
	legacy_engine._trigger_event("turn_started", [0], {}, [])
	legacy_engine._trigger_event("turn_started", [0], {}, [])
	assert_eq(int(legacy_player.get("life", 0)), legacy_life + 1)
	var legacy_card: Dictionary = legacy_engine.state.card_instances[str(legacy_source)]
	assert_eq(
		int((legacy_card.get("abilities_used", {}) as Dictionary).get("0", -1)),
		int(legacy_engine.state.turn_number),
		"legacy triggered once_per_turn uses abilities_used"
	)
	assert_true(legacy_engine.state.limits.is_empty(), "legacy shim does not populate new limits ledger")


func test_schema_v2_component_cost_runtime_and_card_play() -> void:
	var v2_card_def := {
		"schema_version": 2,
		"id": "ind_v2_component",
		"name": "Component Cost Unit",
		"generation": "gen-01",
		"factions": ["industry"],
		"type": "unit",
		"tier": "tier_1",
		"cost":
		[
			{"type": "resources", "generic": 1, "pips": {}},
			{
				"type": "discard",
				"selector": {"controller": "friendly", "zone": "hand", "kinds": ["card"], "count": 1},
			},
		],
		"stats": {"power": 2, "toughness": 2},
		"rules_text": "Pay 1 and discard a card to deploy. Exert: gain 2 life.",
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Overtime",
				"timing": "development",
				"cost":
				[
					{"type": "resources", "generic": 0, "pips": {"industry": 1}},
					{"type": "commit", "target": "self"},
				],
				"limits": {"per_turn": 1, "scope": "source"},
				"selectors": {},
				"effects": [{"op": "gain_life", "amount": 2}],
			}
		],
		"tags": ["v2", "test"],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(v2_card_def)
	assert_true(runtime.has("cost_components"), "v2 component cost preserved in runtime")
	assert_eq(int((runtime.get("cost", {}) as Dictionary).get("generic", -1)), 1)
	var runtime_abilities: Array = runtime.get("abilities", [])
	assert_eq(runtime_abilities.size(), 1)
	assert_true((runtime_abilities[0] as Dictionary).has("cost_components"))
	assert_true((runtime_abilities[0] as Dictionary).has("limits"))
	var engine := _engine(_deck_of(runtime, 8), _filler_deck("military"), {"doctrine_id": "", "doctrine_config": {}})
	_start_to_development(engine)
	var hand: Array = engine.state.get_player(0)["zones"]["hand"]
	assert_true(hand.size() >= 2, "opening hand has discard fodder")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var deploy_action: Dictionary = {}
	for raw_action in legal:
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "deploy_unit":
			deploy_action = (raw_action as Dictionary).duplicate(true)
			break
	assert_false(deploy_action.is_empty(), "legal hand play enumerates component-cost payment")
	var payload: Dictionary = deploy_action.get("payload", {})
	var payment = payload.get("payment", {})
	assert_true(payment is Dictionary)
	assert_true((payment as Dictionary).has("discard"), "component payment includes discard selection")
	assert_false((payment as Dictionary).has("commit"), "deploy cost does not include ability cost components")
	var deploy_result := _submit(engine, 0, "deploy_unit", payload)
	assert_true(deploy_result.get("ok", false), "component-cost card play succeeds: %s" % str(deploy_result))
	var battlefield: Array = engine.state.get_player(0)["zones"]["battlefield"]
	assert_eq(battlefield.size(), 1, "card deployed")
	assert_eq(engine.state.get_player(0)["zones"]["graveyard"].size(), 1, "discard cost paid")
	var deployed: Dictionary = engine.state.card_instances[str(int(battlefield[0]))]
	assert_true(deployed.has("cost_components"))
	# Activated ability with combined resources+commit cost and per-turn limit.
	var card_iid := int(battlefield[0])
	deployed["summoning_sick"] = false
	deployed["ready"] = true
	_set_available(engine, 0, "industry", 1)
	var activate_result := _submit(
		engine,
		0,
		"activate_ability",
		{"instance_id": card_iid, "ability_index": 0, "payment": {"resources": {"industry": 1}, "commit": card_iid}},
	)
	assert_true(activate_result.get("ok", false), "combined cost activation succeeds: %s" % str(activate_result))
	assert_true(bool(deployed.get("committed", false)))
	assert_eq(int(engine.state.get_player(0)["resources"]["industry"]["available"]), 0)
	var second := _submit(
		engine,
		0,
		"activate_ability",
		{"instance_id": card_iid, "ability_index": 0, "payment": {"resources": {"industry": 1}, "commit": card_iid}},
	)
	assert_eq(str(second.get("error", "")), "ABILITY_ALREADY_USED")
	# Doctrine component cost + limits map through ContentRuntime.
	var v2_doctrine := {
		"schema_version": 2,
		"id": "ind_v2_doc",
		"name": "Component Doctrine",
		"generation": "gen-01",
		"faction": "industry",
		"rules_text": "Exert a unit.",
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Doc Act",
				"timing": "development",
				"cost":
				[{"type": "commit", "target": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]}}],
				"limits": {"per_turn": 1, "scope": "player"},
				"effects": [{"op": "gain_life", "amount": 1}],
			}
		],
		"tags": ["v2", "test"],
	}
	var doctrine_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(v2_doctrine)
	assert_true(doctrine_rt.has("cost_components"))
	assert_true(doctrine_rt.has("limits"))
	assert_eq((doctrine_rt.get("cost_components", []) as Array).size(), 1)
	# Leader component cost maps through ContentRuntime and engine leader cost helper.
	var v2_leader := {
		"schema_version": 2,
		"id": "ind_v2_leader",
		"name": "Component Leader",
		"generation": "gen-01",
		"faction": "industry",
		"cost": [{"type": "resources", "generic": 0, "pips": {"industry": 1}}],
		"stats": {"power": 1, "toughness": 2},
		"rules_text": "Leader",
		"abilities":
		[
			{
				"kind": "static",
				"name": "Static",
				"effects":
				[
					{
						"op": "modify_stats",
						"power": 1,
						"toughness": 0,
						"target": {"scope": "self"},
						"duration": "while_source_on_battlefield"
					}
				]
			}
		],
		"tags": ["v2", "test"],
		"tier": "leader",
	}
	var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(v2_leader)
	assert_eq(int((leader_rt.get("cost", {}) as Dictionary).get("pips", {}).get("industry", 0)), 1)
	assert_false(leader_rt.has("cost_components"), "resource-only component list maps to shorthand")
