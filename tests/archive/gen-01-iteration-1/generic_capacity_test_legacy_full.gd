extends "res://tests/framework/test_case.gd"
## Generic resource capacity: neutral pool rules, payment semantics, content conversion,
## PlayerView/UI exposure, Debt exclusion, reusable colored processing, and telemetry.

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const EffectExecutorScript = preload("res://src/core/effect_executor.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const ScenarioMetricsScript = preload("res://src/sim/scenario_metrics.gd")
const UiBoardView = preload("res://src/ui/board_view.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const MechanicsScoringScript = preload("res://src/ai/mechanics_scoring.gd")


func _unit_def(card_id: String, faction: String = "industry", generic: int = 0, pips: Dictionary = {}) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": generic, "pips": pips},
		"power": 1,
		"toughness": 1,
		"abilities": [],
	}


func _directive_def(
	card_id: String, faction: String, effects: Array, generic: int = 0, pips: Dictionary = {}
) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "directive",
		"factions": [faction],
		"cost": {"generic": generic, "pips": pips},
		"effects": effects,
	}


func _deck_of(card: Dictionary, count: int = 8) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(card.duplicate(true))
	return deck


func _filler_deck(faction: String, count: int = 8) -> Array:
	return _deck_of(_unit_def("filler_%s" % faction, faction), count)


func _two_player_engine(
	p1_deck: Array, p2_deck: Array, p1_extras: Dictionary = {}, p2_extras: Dictionary = {}
) -> GameEngine:
	var p1 := {"name": "P1", "primary_faction": "industry", "deck_config": p1_deck}
	var p2 := {"name": "P2", "primary_faction": "military", "deck_config": p2_deck}
	for key in p1_extras.keys():
		p1[key] = p1_extras[key]
	for key in p2_extras.keys():
		p2[key] = p2_extras[key]
	var config := {
		"match_id": "generic_capacity",
		"seed": 17,
		"first_player_seat": 0,
		"players": [p1, p2],
	}
	return GameEngineScript.create_match(config)


func _require_ok(engine: GameEngine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	var result: Dictionary = (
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
	assert_true(result.get("ok", false), "%s should succeed: %s" % [action_type, str(result)])
	return result


func _start_to_development(engine: GameEngine) -> void:
	_require_ok(engine, 0, "start_match", {})
	_require_ok(engine, 0, "end_phase", {})
	_require_ok(engine, 0, "end_phase", {})
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT, "P1 should be in Development")


func _pass_full_turn(engine: GameEngine, actor: int) -> void:
	for _i in range(5):
		_require_ok(engine, actor, "end_phase", {})


func _hand_card_id(engine: GameEngine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


func _resource(player: Dictionary, resource_id: String) -> Dictionary:
	var resources = player.get("resources", {})
	if resources is Dictionary and (resources as Dictionary).get(resource_id, null) is Dictionary:
		return (resources as Dictionary)[resource_id]
	return {}


func _legal_action_for(engine: GameEngine, action_type: String, instance_id: int = -1) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != action_type:
			continue
		if instance_id >= 0:
			var payload: Dictionary = action.get("payload", {})
			if int(payload.get("instance_id", -999999)) != instance_id:
				continue
		return action
	return {}


func test_generic_pool_initialization_view_exposure_and_elimination_cleanup() -> void:
	var engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	assert_true(engine.state.phase == GameStateScript.Phase.SETUP)
	for seat in [0, 1]:
		var player: Dictionary = engine.state.get_player(seat)
		for resource_id in GameStateScript.RESOURCE_IDS:
			assert_true(player["resources"].has(resource_id), "%s pool must exist" % resource_id)
		assert_eq(int(_resource(player, "generic").get("capacity", -1)), 0, "generic starts at 0 capacity")
		assert_eq(int(_resource(player, "generic").get("available", -1)), 0, "generic starts at 0 available")
		assert_eq(player["resources"].size(), 6, "five faction pools plus generic")
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(int(_resource(p1, "industry").get("capacity", 0)), 1)
	assert_eq(int(_resource(p1, "industry").get("available", 0)), 1)
	_require_ok(engine, 0, "start_match", {})
	# PlayerView exposes generic resources for self and public opponents.
	p1["resources"]["generic"] = {"capacity": 2, "available": 1}
	var own_view: Dictionary = engine.get_player_view(0)
	assert_eq(int(own_view["you"]["resources"]["generic"]["capacity"]), 2)
	assert_eq(int(own_view["you"]["resources"]["generic"]["available"]), 1)
	var opp_view: Dictionary = engine.get_player_view(1)
	var p1_public: Dictionary = opp_view["players"][0]
	assert_eq(int(p1_public["resources"]["generic"]["capacity"]), 2, "opponent sees generic capacity")
	assert_eq(int(p1_public["resources"]["generic"]["available"]), 1, "opponent sees generic available")
	var p2: Dictionary = engine.state.get_player(1)
	p2["resources"]["generic"] = {"capacity": 3, "available": 2}
	_require_ok(engine, 1, "concede", {})
	for resource_id in GameStateScript.RESOURCE_IDS:
		assert_eq(int(_resource(p2, resource_id).get("capacity", -1)), 0, "elimination clears %s cap" % resource_id)
		assert_eq(int(_resource(p2, resource_id).get("available", -1)), 0, "elimination clears %s avail" % resource_id)


func test_generic_refresh_at_start_and_no_carryover() -> void:
	var engine := _two_player_engine(_filler_deck("industry", 10), _filler_deck("military", 10))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var unit_id := int(p1["zones"]["hand"][0])
	engine.state.card_instances[str(unit_id)]["cost"] = {"generic": 2, "pips": {}}
	p1["resources"]["generic"] = {"capacity": 2, "available": 2}
	var deploy := _require_ok(engine, 0, "deploy_unit", {"instance_id": unit_id, "payment": {"generic": 2}})
	assert_true(deploy.get("ok", false))
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 0, "generic spending moves available to spent")
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 2, "spending does not reduce generic capacity")
	assert_eq(int(_resource(p1, "industry").get("available", 0)), 1, "colored pool untouched")
	# Finish P1 turn and pass P2's turn back: P1 refreshes generic to capacity.
	_require_ok(engine, 0, "end_phase", {})
	_require_ok(engine, 0, "end_phase", {})
	_require_ok(engine, 0, "end_phase", {})
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 0, "does not refresh on opponent turn")
	_pass_full_turn(engine, 1)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 2, "generic refreshes at Start")
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 2)
	# Take a full turn without spending: unspent generic does not carry over.
	_pass_full_turn(engine, 0)
	_pass_full_turn(engine, 1)
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 2, "unspent generic must not raise capacity")
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 2, "available stays equal to capacity")


func test_payment_validation_generic_pays_generic_only_and_preserves_errors() -> void:
	var engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["industry"] = {"capacity": 2, "available": 2}
	p1["resources"]["generic"] = {"capacity": 2, "available": 2}
	var unit_id := int(p1["zones"]["hand"][0])
	engine.state.card_instances[str(unit_id)]["cost"] = {"generic": 1, "pips": {"industry": 1}}
	var mixed_cost := {"generic": 1, "pips": {"industry": 1}}
	# Valid allocations: generic + pip, or faction-only paying both.
	assert_true(engine._validate_payment(p1, mixed_cost, {"generic": 1, "industry": 1}).get("ok", false))
	assert_true(engine._validate_payment(p1, mixed_cost, {"industry": 2}).get("ok", false))
	# Generic cannot cover the colored pip.
	var generic_only: Dictionary = engine._validate_payment(p1, mixed_cost, {"generic": 1})
	assert_false(generic_only.get("ok", true), "generic cannot pay colored pip")
	assert_eq(str(generic_only.get("error", "")), "INSUFFICIENT_RESOURCES")
	var generic_over: Dictionary = engine._validate_payment(p1, mixed_cost, {"generic": 2})
	assert_false(generic_over.get("ok", true), "generic alone cannot replace the pip even with spare count")
	assert_eq(str(generic_over.get("error", "")), "INSUFFICIENT_RESOURCES")
	var pip_only_cost := {"generic": 0, "pips": {"industry": 1}}
	var generic_for_pip: Dictionary = engine._validate_payment(p1, pip_only_cost, {"generic": 1})
	assert_false(generic_for_pip.get("ok", true), "generic cannot pay a pure colored pip cost")
	assert_eq(str(generic_for_pip.get("error", "")), "INSUFFICIENT_RESOURCES")
	# Existing overpay/unknown/negative/insufficient rules are preserved.
	var overpay: Dictionary = engine._validate_payment(p1, mixed_cost, {"generic": 1, "industry": 2})
	assert_eq(str(overpay.get("error", "")), "INVALID_PAYMENT")
	var generic_overpay: Dictionary = engine._validate_payment(p1, mixed_cost, {"generic": 2, "industry": 1})
	assert_eq(str(generic_overpay.get("error", "")), "INVALID_PAYMENT")
	var unknown: Dictionary = engine._validate_payment(p1, mixed_cost, {"bogus": 1})
	assert_eq(str(unknown.get("error", "")), "INVALID_PAYMENT")
	var negative: Dictionary = engine._validate_payment(p1, mixed_cost, {"generic": -1})
	assert_eq(str(negative.get("error", "")), "INVALID_PAYMENT")
	var negative_colored: Dictionary = engine._validate_payment(p1, mixed_cost, {"industry": -1})
	assert_eq(str(negative_colored.get("error", "")), "INVALID_PAYMENT")
	var too_much_generic: Dictionary = engine._validate_payment(p1, {"generic": 2, "pips": {}}, {"generic": 3})
	assert_eq(str(too_much_generic.get("error", "")), "INSUFFICIENT_RESOURCES")
	var pure_generic_cost := {"generic": 2, "pips": {}}
	assert_true(engine._validate_payment(p1, pure_generic_cost, {"generic": 2}).get("ok", false))
	assert_true(engine._validate_payment(p1, pure_generic_cost, {"generic": 1, "industry": 1}).get("ok", false))
	assert_true(engine._validate_payment(p1, pure_generic_cost, {"industry": 2}).get("ok", false))
	# Engine accepts a generic+colored deploy and rejects a generic-only missing-pip deploy.
	var rejected: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": unit_id, "payment": {"generic": 1}},
			}
		)
	)
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "INSUFFICIENT_RESOURCES")
	assert_true(p1["zones"]["hand"].has(unit_id), "rejected payment keeps card in hand")
	var accepted := _require_ok(
		engine, 0, "deploy_unit", {"instance_id": unit_id, "payment": {"generic": 1, "industry": 1}}
	)
	assert_true(accepted.get("ok", false))
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 1, "generic portion spent from generic")
	assert_eq(int(_resource(p1, "industry").get("available", 0)), 1, "pip spent from faction")
	assert_true(p1["zones"]["battlefield"].has(unit_id))


func test_simple_payment_favors_generic_then_colored_and_plan_exposes_generic() -> void:
	var engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["industry"] = {"capacity": 2, "available": 2}
	p1["resources"]["military"] = {"capacity": 1, "available": 1}
	p1["resources"]["generic"] = {"capacity": 1, "available": 1}
	var unit_id := int(p1["zones"]["hand"][0])
	engine.state.card_instances[str(unit_id)]["cost"] = {"generic": 1, "pips": {"industry": 1}}
	var action := _legal_action_for(engine, "deploy_unit", unit_id)
	assert_false(action.is_empty(), "deploy should be legal")
	assert_eq(
		(action["payload"] as Dictionary).get("payment", {}),
		{"industry": 1, "generic": 1},
		"deterministic default spends generic capacity before extra colored capacity"
	)
	var plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, action)
	assert_eq(int(plan.get("generic", -1)), 1)
	assert_eq(plan.get("required", {}), {"industry": 1})
	assert_eq(plan.get("default", {}), {"industry": 1, "generic": 1})
	assert_eq(int((plan.get("available", {}) as Dictionary).get("generic", -1)), 1)
	assert_eq(int((plan.get("spare", {}) as Dictionary).get("generic", -1)), 1)
	assert_eq(int((plan.get("spare", {}) as Dictionary).get("industry", -1)), 1)
	assert_true(bool(plan.get("needs_choice", false)), "generic and extra colored both can pay generic")
	assert_true((plan.get("resources", []) as Array).has("generic"), "plan resource list includes generic")
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, action, {"generic": 1, "industry": 1}))
	assert_true(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 2}),
		"faction resources can still pay generic costs"
	)
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 1, "military": 1}))
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"generic": 1}), "missing colored pip")
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 2, "generic": 1}), "overpay")
	# Generic + colored split when generic alone is insufficient for a pure generic cost.
	engine.state.card_instances[str(unit_id)]["cost"] = {"generic": 2, "pips": {}}
	p1["resources"]["military"] = {"capacity": 0, "available": 0}
	p1["resources"]["industry"] = {"capacity": 1, "available": 1}
	p1["resources"]["generic"] = {"capacity": 1, "available": 1}
	var action2 := _legal_action_for(engine, "deploy_unit", unit_id)
	assert_false(action2.is_empty(), "generic+colored can pay a generic-only cost")
	assert_eq(
		(action2["payload"] as Dictionary).get("payment", {}),
		{"generic": 1, "industry": 1},
		"default drains generic first then colored"
	)
	# With only generic able to pay the generic portion (no spare colored), no prompt is needed.
	p1["resources"]["industry"] = {"capacity": 2, "available": 1}
	p1["resources"]["generic"] = {"capacity": 2, "available": 2}
	var action3 := _legal_action_for(engine, "deploy_unit", unit_id)
	assert_eq((action3["payload"] as Dictionary).get("payment", {}), {"generic": 2})
	var plan3: Dictionary = LegalActionsScript.payment_plan(engine, 0, action3)
	assert_true(bool(plan3.get("needs_choice", false)), "spare colored resource creates a generic payment choice")


func test_generic_capacity_effect_events_and_unknown_resource_rejected() -> void:
	var generic_dir := _directive_def(
		"dir_generic_cap", "industry", [{"op": "gain_resource_capacity", "faction": "generic", "amount": 2}]
	)
	var engine := _two_player_engine(_deck_of(generic_dir), _filler_deck("military"))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var dir_id := _hand_card_id(engine, 0, "dir_generic_cap")
	assert_true(dir_id >= 0)
	var result := _require_ok(engine, 0, "play_directive", {"instance_id": dir_id, "payment": {}})
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 2)
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 2)
	assert_eq(int(_resource(p1, "industry").get("capacity", 0)), 1, "colored pool unchanged")
	assert_eq(int(_resource(p1, "industry").get("available", 0)), 1)
	var event: Dictionary = {}
	for raw in result.get("events", []):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "resource_capacity_gained":
			event = raw
	assert_false(event.is_empty(), "capacity gain should emit event")
	var payload: Dictionary = event.get("payload", {})
	assert_eq(str(payload.get("faction", "")), "generic", "generic clearly identified in payload")
	assert_eq(int(payload.get("amount", -1)), 2)
	# Reusable executor still supports colored capacity and rejects unknown resources.
	var hash_before := engine.state.state_hash()
	var bad: Dictionary = EffectExecutorScript.apply_effect(
		engine, 0, {"op": "gain_resource_capacity", "faction": "bogus", "amount": 1}, {}, []
	)
	assert_false(bad.get("ok", true))
	assert_eq(str(bad.get("error", "")), "INVALID_EFFECT")
	assert_eq(engine.state.state_hash(), hash_before, "invalid resource must not mutate state")
	var colored: Dictionary = EffectExecutorScript.apply_effect(
		engine, 0, {"op": "gain_resource_capacity", "faction": "industry", "amount": 1}, {}, []
	)
	assert_true(colored.get("ok", false), "colored capacity effects remain supported")
	assert_eq(int(_resource(p1, "industry").get("capacity", 0)), 2)
	# Spend resource supports generic capacity and only reduces that pool's available.
	var spend: Dictionary = EffectExecutorScript.apply_effect(
		engine, 0, {"op": "spend_resource", "faction": "generic", "amount": 1}, {}, []
	)
	assert_true(spend.get("ok", false))
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 1)
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 2)


func test_content_capacity_effects_are_generic_and_wording_updated() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	var keywords_by_id: Dictionary = content.get("keywords_by_id", {})
	var overclock: Dictionary = keywords_by_id.get("overclock", {})
	assert_true(str(overclock.get("description", "")).contains("generic capacity"))
	assert_eq(str((overclock.get("ability_template", {}) as Dictionary)["effects"][0].get("faction", "")), "generic")
	var salvage: Dictionary = keywords_by_id.get("salvage", {})
	assert_true(str(salvage.get("description", "")).contains("generic capacity"))
	var salvage_effects: Array = (salvage.get("ability_template", {}) as Dictionary).get("effects", [])
	assert_eq(str((salvage_effects[0] as Dictionary).get("faction", "")), "generic")
	assert_eq(str((salvage_effects[1] as Dictionary).get("op", "")), "deal_damage_to_player", "life drain unchanged")
	var halden: Dictionary = content.get("leaders_by_id", {}).get("ind_leader_1", {})
	assert_true(str(halden.get("rules_text", "")).contains("gain 1 generic capacity"))
	var halden_trigger: Dictionary = {}
	for raw_ab in halden.get("abilities", []):
		if raw_ab is Dictionary and str((raw_ab as Dictionary).get("trigger", "")) == "unit_deployed":
			halden_trigger = raw_ab
	assert_false(halden_trigger.is_empty())
	assert_eq(str(((halden_trigger.get("effects", []) as Array)[0] as Dictionary).get("faction", "")), "generic")
	var assembly: Dictionary = content.get("doctrines_by_id", {}).get("ind_doctrine_1", {})
	assert_true(str(assembly.get("rules_text", "")).contains("gain 1 generic capacity"))
	assert_eq(
		str(
			(((assembly.get("activated_ability", {}) as Dictionary).get("effects", []) as Array)[1] as Dictionary).get(
				"faction", ""
			)
		),
		"generic"
	)
	var overtime: Dictionary = content.get("cards_by_id", {}).get("ind_card_08", {})
	assert_true(str(overtime.get("rules_text", "")).contains("Gain 2 generic capacity"))
	var overtime_effects: Array = (
		((overtime.get("abilities", []) as Array)[0] as Dictionary).get("effects", []) as Array
	)
	assert_eq(str((overtime_effects[0] as Dictionary).get("faction", "")), "generic")
	assert_eq(int((overtime_effects[0] as Dictionary).get("amount", 0)), 2)
	# All content capacity effects are generic; reminder text no longer says Industry capacity.
	var non_generic: Array = []
	var stale_text: Array = []
	for raw_card in content.get("cards", []):
		var card: Dictionary = raw_card
		if str(card.get("rules_text", "")).contains("Industry capacity"):
			stale_text.append(str(card.get("id", "")))
	for raw_leader in content.get("leaders", []):
		var leader: Dictionary = raw_leader
		if str(leader.get("rules_text", "")).contains("Industry capacity"):
			stale_text.append(str(leader.get("id", "")))
	for raw_doctrine in content.get("doctrines", []):
		var doctrine: Dictionary = raw_doctrine
		if str(doctrine.get("rules_text", "")).contains("Industry capacity"):
			stale_text.append(str(doctrine.get("id", "")))
	if str(overclock.get("description", "")).contains("Industry capacity"):
		stale_text.append("overclock")
	if str(salvage.get("description", "")).contains("Industry capacity"):
		stale_text.append("salvage")
	assert_true(stale_text.is_empty(), "stale capacity wording: %s" % str(stale_text))
	var all_defs: Array = []
	all_defs.append_array(content.get("cards", []))
	all_defs.append_array(content.get("leaders", []))
	all_defs.append_array(content.get("doctrines", []))
	all_defs.append_array(content.get("keywords", []))
	for raw_def in all_defs:
		for effect in _collect_capacity_effects(raw_def):
			if str(effect.get("faction", "")) != "generic":
				non_generic.append(
					"%s:%s" % [str((raw_def as Dictionary).get("id", "")), str(effect.get("faction", ""))]
				)
	assert_true(non_generic.is_empty(), "non-generic capacity effects remain: %s" % str(non_generic))
	# Runtime keyword expansion carries generic capacity.
	var card_runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(
		content.get("cards_by_id", {}).get("ind_card_01", {}), keywords_by_id
	)
	var abilities: Array = card_runtime.get("abilities", [])
	assert_eq(str(((abilities[0] as Dictionary).get("effects", []) as Array)[0].get("faction", "")), "generic")
	# Generic is a resource, never a legal faction for deck construction.
	var starter: Dictionary = ContentDBScript.load_starter_deck("industry")
	var bad_deck: Dictionary = starter.duplicate(true)
	bad_deck["primary_faction"] = "generic"
	var solo_format: Dictionary = content.get("formats", {}).get("solo_starter", {})
	assert_eq(
		str(DeckValidationScript.validate_deck(bad_deck, content, solo_format).get("error", "")),
		"INVALID_PRIMARY_FACTION"
	)


func _collect_capacity_effects(value: Variant) -> Array:
	var out: Array = []
	if value is Dictionary:
		if str((value as Dictionary).get("op", "")) == "gain_resource_capacity":
			out.append(value)
		for child in (value as Dictionary).values():
			out.append_array(_collect_capacity_effects(child))
	elif value is Array:
		for child in value:
			out.append_array(_collect_capacity_effects(child))
	return out


func test_rolling_overtime_and_overclock_content_gain_generic_capacity() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var keywords_by_id: Dictionary = content.get("keywords_by_id", {})
	# Rolling Overtime played from hand: gain 2 generic capacity, no industry capacity.
	var overtime_def: Dictionary = content.get("cards_by_id", {}).get("ind_card_08", {})
	var overtime_runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(overtime_def, keywords_by_id)
	var engine := _two_player_engine(_deck_of(overtime_runtime), _filler_deck("military"))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["industry"] = {"capacity": 2, "available": 2}
	var overtime_id := _hand_card_id(engine, 0, "ind_card_08")
	assert_true(overtime_id >= 0)
	var action := _legal_action_for(engine, "play_directive", overtime_id)
	assert_false(action.is_empty(), "Rolling Overtime should be playable")
	var before_events: int = engine.event_log.size()
	var result: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": action["payload"],
			}
		)
	)
	assert_true(result.get("ok", false), "Rolling Overtime should resolve: %s" % str(result))
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 2, "Rolling Overtime adds generic capacity")
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 2)
	assert_eq(int(_resource(p1, "industry").get("capacity", 0)), 2, "Industry capacity was not increased")
	assert_eq(int(_resource(p1, "industry").get("available", 0)), 0, "cost paid from industry")
	var capacity_event: Dictionary = {}
	for i in range(before_events, engine.event_log.size()):
		var ev: Dictionary = engine.event_log[i]
		if str(ev.get("type", "")) == "resource_capacity_gained":
			capacity_event = ev
	assert_eq(str((capacity_event.get("payload", {}) as Dictionary).get("faction", "")), "generic")
	assert_eq(int((capacity_event.get("payload", {}) as Dictionary).get("amount", 0)), 2)
	# Overclock on a real battlefield unit triggers at its controller's Start Phase.
	var apprentice_def: Dictionary = content.get("cards_by_id", {}).get("ind_card_01", {})
	var apprentice_runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(apprentice_def, keywords_by_id)
	var overclock_engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	var unit_iid: int = overclock_engine._create_card_instance(0, apprentice_runtime, "battlefield")
	overclock_engine.state.get_player(0)["zones"]["battlefield"].append(unit_iid)
	var overclock_unit: Dictionary = overclock_engine.state.card_instances[str(unit_iid)]
	overclock_unit["face_up"] = true
	overclock_unit["ready"] = true
	overclock_unit["summoning_sick"] = false
	_require_ok(overclock_engine, 0, "start_match", {})
	var p1_over := overclock_engine.state.get_player(0)
	assert_eq(int(_resource(p1_over, "generic").get("capacity", 0)), 1, "Overclock 1 adds generic capacity")
	assert_eq(int(_resource(p1_over, "generic").get("available", 0)), 1)
	assert_eq(int(_resource(p1_over, "industry").get("capacity", 0)), 1, "Overclock does not add Industry capacity")


func test_debt_excludes_generic_and_processing_adds_colored_capacity_only() -> void:
	# Debt: paid only from primary available resources, never generic.
	var engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	_require_ok(engine, 0, "start_match", {})
	var p2: Dictionary = engine.state.get_player(1)
	p2["debt"] = 3
	p2["resources"]["military"] = {"capacity": 1, "available": 0}
	p2["resources"]["generic"] = {"capacity": 5, "available": 5}
	for _i in range(5):
		_require_ok(engine, 0, "end_phase", {})
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(p2["debt"]), 0, "debt clears after collection")
	assert_eq(
		int(_resource(p2, "military").get("available", 0)),
		0,
		"refreshed primary capacity paid what it could; generic did not cover the rest"
	)
	assert_eq(int(_resource(p2, "generic").get("available", 0)), 5, "generic is not used for Debt")
	assert_eq(int(_resource(p2, "generic").get("capacity", 0)), 5)
	var collected: Dictionary = {}
	var unpaid_event: Dictionary = {}
	for i in range(engine.event_log.size() - 1, -1, -1):
		var ev: Dictionary = engine.event_log[i]
		if str(ev.get("type", "")) == "debt_paid":
			collected = ev
		elif str(ev.get("type", "")) == "debt_unpaid":
			unpaid_event = ev
	assert_eq(int((collected.get("payload", {}) as Dictionary).get("paid", -1)), 1)
	assert_eq(int((collected.get("payload", {}) as Dictionary).get("unpaid", -1)), 2)
	assert_eq(int((unpaid_event.get("payload", {}) as Dictionary).get("unpaid", -1)), 2)
	# Processing still adds capacity to the processed card's colored faction.
	var proc_engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	_start_to_development(proc_engine)
	var p1: Dictionary = proc_engine.state.get_player(0)
	var hand_id := int(p1["zones"]["hand"][0])
	var bad_choice: Dictionary = (
		proc_engine
		. submit_action(
			{
				"action_id": int(proc_engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": hand_id, "resource_faction": "generic"},
			}
		)
	)
	assert_false(bad_choice.get("ok", true), "generic is not a valid processing faction")
	assert_eq(str(bad_choice.get("error", "")), "INVALID_PROCESS_CHOICE")
	var proc_result := _require_ok(
		proc_engine, 0, "process_card", {"instance_id": hand_id, "resource_faction": "industry"}
	)
	assert_eq(int(_resource(p1, "industry").get("capacity", 0)), 2, "processing adds colored capacity")
	assert_eq(int(_resource(p1, "industry").get("available", 0)), 2)
	assert_eq(int(_resource(p1, "generic").get("capacity", 0)), 0, "processing does not add generic capacity")
	assert_eq(int(_resource(p1, "generic").get("available", 0)), 0)
	var processed_event: Dictionary = {}
	for raw in proc_result.get("events", []):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "unit_processed":
			processed_event = raw
	assert_eq(str((processed_event.get("payload", {}) as Dictionary).get("resource_faction", "")), "industry")


func test_generic_capacity_telemetry_summary_and_ui_helpers() -> void:
	var fake_engine := {
		"event_log":
		[
			{"type": "resource_capacity_gained", "actor": 0, "payload": {"faction": "generic", "amount": 2}},
			{"type": "resource_capacity_gained", "actor": 1, "payload": {"faction": "industry", "amount": 1}},
		],
		"state": {"players": []},
	}
	var summary: Dictionary = BalanceMetricsScript.summarize(fake_engine)
	var counters: Dictionary = summary.get("counters", {})
	assert_eq(int(counters.get("capacity_gained", 0)), 3, "capacity_gained remains total capacity")
	assert_eq(int(counters.get("generic_capacity_gained", 0)), 2, "generic capacity tracked separately")
	assert_eq(int((summary["counters_by_seat"] as Dictionary)["0"]["generic_capacity_gained"]), 2)
	assert_eq(int((summary["counters_by_seat"] as Dictionary)["1"]["generic_capacity_gained"]), 0)
	var player := {
		"resources":
		{
			"industry": {"capacity": 1, "available": 1},
			"generic": {"capacity": 2, "available": 1},
		}
	}
	assert_eq(ScenarioMetricsScript.total_capacity(player), 3, "total capacity includes generic")
	assert_eq(ScenarioMetricsScript.resource_capacity(player, "generic"), 2)
	assert_eq(UiBoardView.resource_summary(player), "IND 1/1, GEN 1/2")


func test_heuristic_values_generic_capacity_lower_and_debt_ignores_generic() -> void:
	var view := {
		"players":
		[
			{
				"seat": 1,
				"primary_faction": "military",
				"resources":
				{
					"military": {"capacity": 0, "available": 0},
					"generic": {"capacity": 5, "available": 5},
				},
			}
		],
		"you": {},
	}
	var generic_effect := {"op": "gain_resource_capacity", "faction": "generic", "amount": 1}
	var colored_effect := {"op": "gain_resource_capacity", "faction": "industry", "amount": 1}
	var generic_score: int = HeuristicBotScript._score_effect(view, 0, generic_effect, {})
	var colored_score: int = HeuristicBotScript._score_effect(view, 0, colored_effect, {})
	assert_greater(generic_score, 0, "generic capacity still has positive value")
	assert_less(generic_score, colored_score, "generic capacity is worth less than faction capacity")
	assert_eq(
		MechanicsScoringScript.debt_value(view, 1, 2),
		2,
		"Debt value counts only primary capacity, not generic capacity"
	)
