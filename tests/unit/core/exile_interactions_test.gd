extends "res://tests/unit/core/exile_test_support.gd"
## Deterministic tests for Leader/return/edge-case interactions and telemetry hooks.


func test_leader_exile_on_death_and_direct_exile_and_return_from_exile() -> void:
	var engine := _two_player_engine(
		_deck_of(_directive_ward()),
		_deck_of(_unit_card("mil_filler", "military")),
		{
			"leader_config": _leader_config("industry"),
		}
	)
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var p1: Dictionary = engine.state.get_player(0)
	var leader_id := int(p1["leader"]["instance_id"])
	_require_ok(engine, 0, "deploy_leader", {"payment": {}})
	assert_true(p1["zones"]["battlefield"].has(leader_id))
	_play_directive(engine, 0, "dir_ward", [{"instance_id": leader_id}])
	assert_true(bool(engine.state.card_instances[str(leader_id)].get("exile_on_death", false)))
	var baseline: int = engine.event_log.size()
	var destroy_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
		{},
		destroy_events,
		{"instance_id": leader_id}
	)
	var events := _events_since(engine, baseline)
	assert_true(p1["zones"]["exile"].has(leader_id), "warded Leader is exiled instead of destroyed")
	assert_false(p1["zones"]["leader_zone"].has(leader_id), "Leader does not return to Leader Zone")
	assert_false(p1["zones"]["graveyard"].has(leader_id))
	assert_eq(int(p1["leader"].get("tax_generic", -1)), 0, "exile does not add Leader tax")
	assert_true(_events_of_type(events, "leader_destroyed").is_empty(), "no leader_destroyed trigger")
	assert_true(_events_of_type(destroy_events, "leader_destroyed").is_empty())
	var left := _event_of_type(destroy_events, "leader_left_battlefield")
	assert_eq(str(left.get("payload", {}).get("reason", "")), "exiled")
	# Leader in exile cannot be deployed from the Leader Zone.
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var deploy_actions := 0
	for raw in legal:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "deploy_leader":
			deploy_actions += 1
	assert_eq(deploy_actions, 0, "no legal deploy_leader action while Leader is exiled")
	var invalid_deploy := _action(engine, 0, "deploy_leader", {"payment": {}})
	assert_false(bool(invalid_deploy.get("ok", false)))
	assert_eq(str(invalid_deploy.get("error", "")), "LEADER_NOT_AVAILABLE")
	# return_from_exile returns a Leader to the Leader Zone with unchanged tax.
	var return_events: Array = []
	var returned := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "return_from_exile", "target": {"scope": "own_exile_card"}},
		{},
		return_events,
		{"instance_id": leader_id}
	)
	assert_true(returned.get("ok", false), "return_from_exile should return Leader")
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "Leader returns to Leader Zone")
	assert_false(p1["zones"]["exile"].has(leader_id))
	assert_eq(int(p1["leader"].get("tax_generic", -1)), 0, "return from exile leaves tax unchanged")
	var return_event := _event_of_type(return_events, "card_returned_from_exile")
	assert_eq(str(return_event.get("payload", {}).get("to_zone", "")), "leader_zone")
	var redeploy := _action(engine, 0, "deploy_leader", {"payment": {}})
	assert_true(redeploy.get("ok", false), "returned Leader can be deployed again: %s" % str(redeploy))
	# Directly exiling an opponent's deployed Leader sends it to exile without tax or death triggers.
	var enemy_leader_id := int(engine.state.get_player(1)["leader"]["instance_id"])
	var setup_events: Array = []
	engine._apply_deploy_leader(1, {"payment": {}}, setup_events)
	var baseline_enemy: int = engine.event_log.size()
	var exile_result := _apply_effect(
		engine, 0, {"op": "exile", "target": {"scope": "any_permanent"}}, {"instance_id": enemy_leader_id}
	)
	assert_true(exile_result.get("ok", false), "exiling enemy Leader should succeed")
	var p2: Dictionary = engine.state.get_player(1)
	var enemy_events := _events_since(engine, baseline_enemy)
	assert_true(p2["zones"]["exile"].has(enemy_leader_id), "enemy Leader is in its owner's exile")
	assert_false(p2["zones"]["leader_zone"].has(enemy_leader_id))
	assert_eq(int(p2["leader"].get("tax_generic", -1)), 0, "direct exile does not add tax")
	assert_true(_events_of_type(enemy_events, "leader_destroyed").is_empty(), "no leader death trigger")
	var enemy_left := _event_of_type(enemy_events, "leader_left_battlefield")
	assert_eq(str(enemy_left.get("payload", {}).get("reason", "")), "exiled")


func test_return_from_exile_moves_nonleader_to_hand_and_resets_status() -> void:
	var deck: Array = [
		_directive_return().duplicate(true),
		_directive_return().duplicate(true),
		_directive_return().duplicate(true),
		_directive_return().duplicate(true),
	]
	var engine := _two_player_engine(deck, _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var exiled := _spawn_exile_card(engine, 0, "exiled_unit", "unit")
	var card: Dictionary = engine.state.card_instances[str(exiled)]
	card["exile_on_death"] = true
	card["damage"] = 2
	card["committed"] = true
	card["ready"] = true
	card["summoning_sick"] = true
	card["pinned"] = true
	var baseline: int = engine.event_log.size()
	_play_directive(engine, 0, "dir_return", [{"instance_id": exiled}])
	var events := _events_since(engine, baseline)
	assert_true(p1["zones"]["hand"].has(exiled), "non-Leader returns from exile to hand")
	assert_false(p1["zones"]["exile"].has(exiled))
	assert_false(bool(card.get("face_up", true)), "card in hand is face down")
	assert_eq(int(card.get("damage", -1)), 0)
	assert_false(bool(card.get("committed", true)))
	assert_false(bool(card.get("ready", true)))
	assert_false(bool(card.get("summoning_sick", true)))
	assert_false(card.has("pinned"))
	assert_false(bool(card.get("exile_on_death", false)), "returned card loses permanent ward")
	var returned := _event_of_type(events, "card_returned_from_exile")
	assert_eq(str(returned.get("payload", {}).get("to_zone", "")), "hand")
	assert_eq(str(returned.get("payload", {}).get("reason", "")), "return_from_exile")
	# No legal targets: own_exile_card has no targets now, and playing is rejected.
	var valid := EffectExecutorScript.validate_effect_targets(
		engine, 0, [{"op": "return_from_exile", "target": {"scope": "own_exile_card"}}], []
	)
	assert_false(bool(valid.get("ok", false)), "no legal target for empty exile")
	assert_eq(str(valid.get("error", "")), "INVALID_TARGET")
	var hand_card_id := _find_in_hand(engine, 0, "dir_return")
	assert_true(hand_card_id >= 0)
	# Play the directive with no targets should be rejected.
	var invalid_play := _action(engine, 0, "play_directive", {"instance_id": hand_card_id, "payment": {}})
	assert_false(bool(invalid_play.get("ok", false)), "directive without legal target is rejected")
	assert_eq(str(invalid_play.get("error", "")), "INVALID_TARGET")
	assert_true(p1["zones"]["hand"].has(exiled), "exiled unit stays returned in hand")


func test_exile_op_edge_cases_targeting_and_each() -> void:
	var engine := _two_player_engine(
		_deck_of(_unit_card("ind_filler", "industry")), _deck_of(_unit_card("mil_filler", "military"))
	)
	_start_to_development(engine)
	_ensure_manual_resources(engine, 0)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_unit := _spawn_permanent(engine, 0, "own_unit", "unit", 1, 1)
	var exiled_unit := _spawn_exile_card(engine, 0, "already_exiled", "unit")
	var enemy_a := _spawn_permanent(engine, 1, "enemy_a", "unit", 1, 1)
	var enemy_b := _spawn_permanent(engine, 1, "enemy_b", "unit", 1, 1)
	var token_id := TokenHelperScript.create_token(engine, 1, "test_worker_token")
	# Invalid targets.
	var bad_empty := _apply_effect(
		engine, 0, {"op": "exile", "target": {"scope": "any_permanent"}}, {"instance_id": 99999}
	)
	assert_false(bool(bad_empty.get("ok", false)))
	assert_eq(str(bad_empty.get("error", "")), "INVALID_TARGET")
	var bad_already := _apply_effect(
		engine, 0, {"op": "exile", "target": {"scope": "any_exile_card"}}, {"instance_id": exiled_unit}
	)
	assert_false(bool(bad_already.get("ok", false)), "already exiled card cannot be exiled again")
	assert_eq(str(bad_already.get("error", "")), "INVALID_TARGET")
	var bad_scope := _apply_effect(
		engine, 0, {"op": "exile", "target": {"scope": "any_permanent"}}, {"instance_id": exiled_unit}
	)
	assert_false(bool(bad_scope.get("ok", false)), "any_permanent excludes exile zone")
	var bad_blink_enemy := _apply_effect(
		engine, 0, {"op": "blink", "target": {"scope": "friendly_permanent"}}, {"instance_id": enemy_a}
	)
	assert_false(bool(bad_blink_enemy.get("ok", false)), "blink cannot target enemy permanent")
	var bad_blink_exile := _apply_effect(
		engine, 0, {"op": "blink", "target": {"scope": "friendly_permanent"}}, {"instance_id": exiled_unit}
	)
	assert_false(bool(bad_blink_exile.get("ok", false)))
	var bad_ward_grave := _apply_effect(
		engine, 0, {"op": "exile_on_death", "target": {"scope": "any_graveyard_card"}}, {"instance_id": 99999}
	)
	assert_false(bool(bad_ward_grave.get("ok", false)))
	var bad_ward_unit := _apply_effect(
		engine, 0, {"op": "exile_on_death", "target": {"scope": "friendly_unit"}}, {"instance_id": enemy_a}
	)
	assert_false(bool(bad_ward_unit.get("ok", false)), "ward cannot target enemy unit")
	var bad_return_battlefield := _apply_effect(
		engine, 0, {"op": "return_from_exile", "target": {"scope": "any_permanent"}}, {"instance_id": own_unit}
	)
	assert_false(bool(bad_return_battlefield.get("ok", false)))
	assert_eq(str(bad_return_battlefield.get("error", "")), "INVALID_TARGET")
	var bad_duration := _apply_effect(
		engine,
		0,
		{"op": "exile_on_death", "target": {"scope": "friendly_unit"}, "duration": "bogus"},
		{"instance_id": own_unit}
	)
	assert_false(bool(bad_duration.get("ok", false)))
	assert_eq(str(bad_duration.get("error", "")), "INVALID_EFFECT")
	# Each exile removes every opposing unit and vanishes tokens.
	var each_result := _apply_effect(engine, 0, {"op": "exile", "each": true, "target": {"scope": "opposing_unit"}}, {})
	assert_true(each_result.get("ok", false), "each exile resolves")
	assert_true(p2["zones"]["exile"].has(enemy_a), "each exiles enemy A")
	assert_true(p2["zones"]["exile"].has(enemy_b), "each exiles enemy B")
	assert_false(p2["zones"]["battlefield"].has(enemy_a))
	assert_false(engine.state.card_instances.has(str(token_id)), "each exile erases token")
	assert_false(p2["zones"]["exile"].has(token_id))
	# Each blink returns every friendly unit and clears temporary state.
	var each_blink := _apply_effect(engine, 0, {"op": "blink", "each": true, "target": {"scope": "friendly_unit"}}, {})
	assert_true(each_blink.get("ok", false), "each blink resolves")
	assert_true(p1["zones"]["battlefield"].has(own_unit))
	assert_true(bool(engine.state.card_instances[str(own_unit)].get("summoning_sick", false)))
	assert_eq((_events_of_type(each_blink.get("events", []), "card_exiled") as Array).size(), 1)
	# LegalActions enumerates legal exile targets for a directive.
	var legal_engine := _two_player_engine(
		_deck_of(
			_directive_card("dir_exile_opp", "underworld", [{"op": "exile", "target": {"scope": "opposing_unit"}}])
		),
		_deck_of(_unit_card("mil_filler", "military"))
	)
	_start_to_development(legal_engine)
	var opp_unit := _spawn_permanent(legal_engine, 1, "legal_target", "unit", 1, 1)
	var legal_actions: Array = LegalActionsScript.list_legal_actions(legal_engine)
	var found_target := false
	for raw_action in legal_actions:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		if str(action.get("type", "")) != "play_directive":
			continue
		var payload: Dictionary = action.get("payload", {})
		var targets: Array = payload.get("targets", [])
		if targets.size() == 1 and int((targets[0] as Dictionary).get("instance_id", -1)) == opp_unit:
			found_target = true
	assert_true(found_target, "legal actions should include directive target for exile")


func test_heuristic_bot_scores_exile_actions_from_player_view_only() -> void:
	var bot_deck := _deck_of(_directive_exile("dir_exile_opp", "opposing_unit"))
	var engine := _two_player_engine(bot_deck, _deck_of(_unit_card("mil_filler", "military")))
	_start_to_development(engine)
	var victim := _spawn_permanent(engine, 1, "bot_target", "unit", 2, 2)
	var view: Dictionary = engine.get_player_view(0)
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var chosen: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(chosen.get("type", "")), "play_directive", "bot should choose the exile directive")
	var targets: Array = (chosen.get("payload", {}) as Dictionary).get("targets", [])
	assert_eq(targets.size(), 1)
	assert_eq(int((targets[0] as Dictionary).get("instance_id", -1)), victim, "bot targets the opposing unit")
	# Each exile scoring also works through the PlayerView-only helper.
	var each_view := view.duplicate(true)
	assert_greater(
		ExileScores.score_each(each_view, 0, "exile", "opposing_unit"), 0, "each exile scores opposing units positively"
	)


func test_exile_metrics_scenario_hooks_and_content_runtime_passthrough() -> void:
	var engine := _run_exile_script()
	var snapshot: Dictionary = ScenarioMetricsScript.snapshot(engine)
	assert_true(snapshot.has("own_exile"), "scenario snapshot tracks own exile")
	assert_true(snapshot.has("opp_exile"), "scenario snapshot tracks opponent exile")
	assert_eq(int(snapshot.get("opp_exile", -1)), 1, "scenario snapshot reads exile zone size")
	var telemetry: Dictionary = BalanceMetricsScript.summarize(engine)
	var counters: Dictionary = telemetry.get("counters", {})
	assert_eq(int(counters.get("cards_exiled", 0)), 1, "telemetry counts exiled cards")
	assert_eq(int(counters.get("tokens_exiled", 0)), 0)
	assert_eq(int(counters.get("cards_blinked", 0)), 0)
	var card_stats: Dictionary = telemetry.get("card_stats_by_seat", {}).get("0", {})
	assert_eq(int(card_stats.get("victim_unit", {}).get("exiled", 0)), 1, "card exiled stat tracked")
	var fake := {
		"event_log":
		[
			{"type": "card_exiled", "actor": 0, "payload": {"card_id": "u1", "reason": "exile", "token": false}},
			{"type": "card_exiled", "actor": 0, "payload": {"card_id": "t1", "reason": "exile", "token": true}},
			{"type": "card_exiled", "actor": 0, "payload": {"card_id": "u2", "reason": "blink", "token": false}},
			{"type": "card_returned_from_exile", "actor": 0, "payload": {"card_id": "u2", "to_zone": "battlefield"}},
			{"type": "exile_on_death_granted", "actor": 0, "payload": {"card_id": "u3"}},
		],
		"state": {"players": []},
	}
	var fake_counters: Dictionary = BalanceMetricsScript.summarize(fake).get("counters", {})
	assert_eq(int(fake_counters.get("cards_exiled", 0)), 1)
	assert_eq(int(fake_counters.get("tokens_exiled", 0)), 1)
	assert_eq(int(fake_counters.get("cards_blinked", 0)), 1)
	assert_eq(int(fake_counters.get("cards_returned_from_exile", 0)), 1)
	assert_eq(int(fake_counters.get("exile_on_death_granted", 0)), 1)
	# ContentRuntime passes closed-vocabulary exile effects through unchanged.
	var directive_def := {
		"id": "test_exile_directive",
		"name": "Test Exile",
		"type": "directive",
		"factions": ["underworld"],
		"tier": "tier_1",
		"cost": {"generic": 1, "pips": {"underworld": 1}},
		"rules_text": "Exile target permanent.",
		"abilities":
		[
			{
				"kind": "activated",
				"timing": "development",
				"effects": [{"op": "exile", "target": {"scope": "any_permanent"}}],
			}
		],
	}
	var runtime := ContentRuntimeScript.card_def_to_runtime(directive_def)
	var runtime_fx: Array = runtime.get("effects", [])
	assert_eq(runtime_fx.size(), 1)
	assert_eq(str((runtime_fx[0] as Dictionary).get("op", "")), "exile")
	assert_eq(str(((runtime_fx[0] as Dictionary).get("target", {}) as Dictionary).get("scope", "")), "any_permanent")
	var unit_def := {
		"id": "test_ward_unit",
		"name": "Test Ward",
		"type": "unit",
		"factions": ["government"],
		"tier": "tier_2",
		"cost": {"generic": 1, "pips": {"government": 1}},
		"stats": {"power": 1, "toughness": 2},
		"rules_text": "When this would be destroyed, exile it instead.",
		"abilities":
		[
			{
				"kind": "activated",
				"timing": "development",
				"cost": {"generic": 1, "pips": {"government": 1}},
				"effects": [{"op": "exile_on_death", "target": {"scope": "friendly_unit"}, "duration": "permanent"}],
			}
		],
	}
	var unit_runtime := ContentRuntimeScript.card_def_to_runtime(unit_def)
	var abilities: Array = unit_runtime.get("abilities", [])
	assert_eq(abilities.size(), 1)
	var effect0: Dictionary = (abilities[0] as Dictionary).get("effects", [])[0]
	assert_eq(str(effect0.get("op", "")), "exile_on_death")
	assert_eq(str(effect0.get("duration", "")), "permanent")
