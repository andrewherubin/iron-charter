extends "res://tests/framework/test_case.gd"
## Deterministic coverage for the mechanics showcase cards added to Gen-1 content:
## processed-pile reclaim/movement, exile/blink/death-exile/return, graveyard-source triggers,
## and sacrifice effects/triggers/conditions.

const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const EffectExecutorScript = preload("res://src/core/effect_executor.gd")
const TokenHelperScript = preload("res://src/core/token_helper.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func _content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	return content


func _card_runtime(content: Dictionary, card_id: String) -> Dictionary:
	var card_def: Dictionary = content.get("cards_by_id", {}).get(card_id, {})
	assert_false(card_def.is_empty(), "%s should exist in content" % card_id)
	return ContentRuntimeScript.card_def_to_runtime(card_def, content.get("keywords_by_id", {}))


func _filler_unit(card_id: String, faction: String, power: int = 1, toughness: int = 1) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


func _new_engine(
	content: Dictionary, p1_faction: String = "industry", p2_faction: String = "military", p1_options: Dictionary = {}
) -> GameEngine:
	var p1_deck: Array = []
	for _i in range(12):
		p1_deck.append(_filler_unit("filler_p1_%d" % _i, p1_faction))
	var p2_deck: Array = []
	for _i in range(12):
		p2_deck.append(_filler_unit("filler_p2_%d" % _i, p2_faction))
	var p0 := {"name": "P1", "primary_faction": p1_faction, "deck_config": p1_deck}
	for key in p1_options.keys():
		p0[key] = p1_options[key]
	var p1 := {"name": "P2", "primary_faction": p2_faction, "deck_config": p2_deck}
	return (
		GameEngineScript
		. create_match(
			{
				"match_id": "showcase_mechanics_content",
				"seed": 5150,
				"first_player_seat": 0,
				"players": [p0, p1],
				"token_defs": ContentRuntimeScript.token_defs_to_runtime(content.get("tokens", [])),
			}
		)
	)


func _act(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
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


func _ok(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	var result := _act(engine, actor, action_type, payload)
	assert_true(result.get("ok", false), "%s should succeed: %s" % [action_type, str(result)])
	return result


func _start_to_development(engine) -> void:
	_ok(engine, 0, "start_match", {})
	_ok(engine, 0, "end_phase", {})
	_ok(engine, 0, "end_phase", {})
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT, "engine should be in development")


func _set_resources(engine, seat: int, amount: int = 10) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	for resource_id in engine.state.RESOURCE_IDS:
		player["resources"][resource_id] = {"capacity": amount, "available": amount}


func _submit_legal(engine, action: Dictionary) -> Dictionary:
	var chosen: Dictionary = action.duplicate(true)
	chosen["action_id"] = int(engine.state.next_action_id)
	var result: Dictionary = engine.submit_action(chosen)
	assert_true(result.get("ok", false), "legal action should succeed: %s" % str(result))
	return result


func _inject_to_hand(engine, seat: int, runtime: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime.duplicate(true), "hand")
	engine.state.get_player(seat)["zones"]["hand"].append(iid)
	return iid


func _inject_battlefield(engine, seat: int, runtime: Dictionary, ready: bool = true) -> int:
	var iid: int = engine._create_card_instance(seat, runtime.duplicate(true), "battlefield")
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	return iid


func _inject_processed(engine, seat: int, runtime: Dictionary, faction: String) -> int:
	var iid: int = engine._create_card_instance(seat, runtime.duplicate(true), "processing_zone")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["processing_zone"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "processing_zone"
	card["face_up"] = true
	card["processed_faction"] = faction
	var resources: Dictionary = player.get("resources", {})
	if resources.has(faction):
		resources[faction]["capacity"] = int(resources[faction].get("capacity", 0)) + 1
		resources[faction]["available"] = int(resources[faction].get("available", 0)) + 1
	return iid


func _inject_exile(engine, seat: int, runtime: Dictionary) -> int:
	var iid: int = engine._create_card_instance(seat, runtime.duplicate(true), "exile")
	var player: Dictionary = engine.state.get_player(seat)
	player["zones"]["exile"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "exile"
	card["face_up"] = true
	card["ready"] = false
	return iid


func _find_legal_for(engine, actor: int, action_type: String, instance_id: int) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != action_type or int(action.get("actor", -1)) != actor:
			continue
		if int((action.get("payload", {}) as Dictionary).get("instance_id", -1)) == instance_id:
			return action
	return {}


func _find_activate(engine, actor: int, instance_id: int, ability_index: int = -1, target_id: int = -1) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "activate_ability" or int(action.get("actor", -1)) != actor:
			continue
		var payload: Dictionary = action.get("payload", {})
		if int(payload.get("instance_id", -1)) != instance_id:
			continue
		if ability_index >= 0 and int(payload.get("ability_index", -1)) != ability_index:
			continue
		if target_id >= 0:
			var targets: Array = payload.get("targets", [])
			if targets.is_empty():
				continue
			if int((targets[0] as Dictionary).get("instance_id", -1)) != target_id:
				continue
		return action
	return {}


func _find_directive_play(engine, actor: int, instance_id: int, target_id: int) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "play_directive" or int(action.get("actor", -1)) != actor:
			continue
		var payload: Dictionary = action.get("payload", {})
		if int(payload.get("instance_id", -1)) != instance_id:
			continue
		var targets: Array = payload.get("targets", [])
		if targets.is_empty():
			continue
		if int((targets[0] as Dictionary).get("instance_id", -1)) == target_id:
			return action
	return {}


func _drain_pending(engine) -> void:
	for _i in range(32):
		if engine.state.pending_decision.is_empty() and engine.state.pending_triggers.is_empty():
			return
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		var chosen := {}
		for preferred in ["resolve_trigger", "resolve_operation", "order_triggers", "end_phase"]:
			for raw in legal:
				if raw is Dictionary and str((raw as Dictionary).get("type", "")) == str(preferred):
					chosen = raw
					break
			if not chosen.is_empty():
				break
		if chosen.is_empty():
			for raw2 in legal:
				if raw2 is Dictionary and str((raw2 as Dictionary).get("type", "")) != "concede":
					chosen = raw2
					break
		assert_false(chosen.is_empty(), "pending decision must offer a legal response")
		if chosen.is_empty():
			return
		_submit_legal(engine, chosen)


func _events_since(engine, baseline: int) -> Array:
	if baseline >= engine.event_log.size():
		return []
	return engine.event_log.slice(baseline)


func _count_events(events: Array, event_type: String) -> int:
	var count := 0
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			count += 1
	return count


func _first_event(events: Array, event_type: String) -> Dictionary:
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			return raw
	return {}


func _resolved_triggers(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		if str(event.get("type", "")) != "ability_trigger_resolved":
			continue
		var payload: Dictionary = event.get("payload", {}) if event.get("payload", {}) is Dictionary else {}
		(
			out
			. append(
				{
					"source_instance_id": int(payload.get("source_instance_id", -1)),
					"trigger": str(payload.get("trigger", "")),
				}
			)
		)
	return out


func _has_resolved_trigger(events: Array, source_instance_id: int, trigger: String) -> bool:
	for raw in _resolved_triggers(events):
		var entry: Dictionary = raw
		if int(entry.get("source_instance_id", -1)) == source_instance_id and str(entry.get("trigger", "")) == trigger:
			return true
	return false


func test_showcase_card_definitions_and_vocabulary() -> void:
	var content := _content()
	var expected := {
		"ind_card_11": "tier_2",
		"mil_card_11": "tier_3",
		"com_card_11": "tier_2",
		"gov_card_11": "tier_3",
		"gov_card_12": "tier_2",
		"und_card_11": "tier_2",
	}
	for card_id in expected.keys():
		var def: Dictionary = content.get("cards_by_id", {}).get(str(card_id), {})
		assert_false(def.is_empty(), "%s should exist in content" % str(card_id))
		assert_eq(str(def.get("tier", "")), str(expected[card_id]), "%s tier" % str(card_id))
		assert_ne(str(def.get("tier", "")), "leader", "showcase cards must not use leader tier")
	# Industry: processed-pile movement, reclaim, and processing_left trigger.
	var ind := _card_runtime(content, "ind_card_11")
	assert_eq((ind.get("abilities", []) as Array).size(), 2)
	assert_eq(str((ind["abilities"][0] as Dictionary).get("trigger", "")), "processing_left")
	assert_eq(str((ind["abilities"][1] as Dictionary).get("kind", "")), "activated")
	assert_true(
		"capacity" in str(content["cards_by_id"]["ind_card_11"].get("rules_text", "")),
		"Reclamation Works rules text must explain capacity loss"
	)
	# Military: blink.
	var mil := _card_runtime(content, "mil_card_11")
	assert_eq(str((mil.get("effects", [])[0] as Dictionary).get("op", "")), "blink")
	# Commerce: graveyard-source card_entered_graveyard trigger with another_card.
	var com_def: Dictionary = content["cards_by_id"]["com_card_11"]
	var com_ability: Dictionary = (com_def.get("abilities", []) as Array)[0]
	assert_eq(str(com_ability.get("source_zone", "")), "graveyard")
	assert_eq(str(com_ability.get("trigger", "")), "card_entered_graveyard")
	assert_eq(str(com_ability.get("condition", "")), "another_card")
	assert_true(bool(com_ability.get("once_per_turn", false)))
	# Government: exile + return_from_exile, and exile_on_death.
	var gov_exile := _card_runtime(content, "gov_card_11")
	var gov_effects: Array = gov_exile.get("effects", [])
	assert_eq(str((gov_effects[0] as Dictionary).get("op", "")), "exile")
	assert_eq(str((gov_effects[1] as Dictionary).get("op", "")), "return_from_exile")
	assert_true(bool((gov_effects[1] as Dictionary).get("each", false)))
	var gov_ward := _card_runtime(content, "gov_card_12")
	var ward_ability: Dictionary = (gov_ward.get("abilities", []) as Array)[0]
	var ward_effect: Dictionary = (ward_ability.get("effects", []) as Array)[0]
	assert_eq(str(ward_effect.get("op", "")), "exile_on_death")
	assert_eq(str(ward_effect.get("duration", "")), "while_source_on_battlefield")
	# Underworld: sacrifice + unit/permanent/leader sacrifice triggers and nontoken conditions.
	var und_def: Dictionary = content["cards_by_id"]["und_card_11"]
	var und_abilities: Array = und_def.get("abilities", [])
	assert_eq(und_abilities.size(), 4)
	assert_eq(str(((und_abilities[0] as Dictionary).get("effects", [])[0] as Dictionary).get("op", "")), "sacrifice")
	var sacrifice_triggers := {}
	for raw in und_abilities:
		var ability: Dictionary = raw
		if str(ability.get("kind", "")) == "triggered":
			sacrifice_triggers[str(ability.get("trigger", ""))] = str(ability.get("condition", ""))
	assert_true(sacrifice_triggers.has("unit_sacrificed"))
	assert_true(sacrifice_triggers.has("permanent_sacrificed"))
	assert_true(sacrifice_triggers.has("leader_sacrificed"))
	assert_eq(str(sacrifice_triggers["unit_sacrificed"]), "sacrificed_nontoken")
	assert_eq(str(sacrifice_triggers["permanent_sacrificed"]), "sacrificed_nontoken")


func test_scenario_probe_exercises_all_showcase_mechanics() -> void:
	var result: Dictionary = ScenarioProbeScript.run_all({})
	assert_true(result.get("ok", false), "scenario probe should pass: %s" % str(result.get("errors", [])))
	var cards: Dictionary = result.get("cards", {})
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "manifest should load")
	var counts: Dictionary = (manifest as Dictionary).get("counts", {}) if manifest is Dictionary else {}
	assert_eq(cards.size(), int(counts.get("cards", -1)), "all manifest cards probed")
	for card_id in ["ind_card_11", "mil_card_11", "com_card_11", "gov_card_11", "gov_card_12", "und_card_11"]:
		assert_true(cards.has(card_id), "%s probed" % card_id)
		var probe: Dictionary = cards[card_id]
		assert_true(bool(probe.get("ok", false)), "%s probe ok: %s" % [card_id, str(probe.get("error", ""))])
		assert_true(bool(probe.get("measured", false)), "%s probe measured" % card_id)
	var mechanics: Dictionary = result.get("mechanics", {})
	var ops_exercised: Array = mechanics.get("ops_exercised", [])
	for op in [
		"reclaim_processed",
		"move_from_processing",
		"exile",
		"blink",
		"exile_on_death",
		"return_from_exile",
		"sacrifice",
	]:
		assert_true(ops_exercised.has(op), "effect op %s should be exercised" % op)
	var triggers_exercised: Array = mechanics.get("triggers_exercised", [])
	for trigger in [
		"processing_left",
		"card_entered_graveyard",
		"unit_sacrificed",
		"permanent_sacrificed",
		"leader_sacrificed",
	]:
		assert_true(triggers_exercised.has(trigger), "trigger %s should be exercised" % trigger)
	var scopes_exercised: Array = mechanics.get("scopes_exercised", [])
	for scope in ["any_processed", "friendly_permanent", "own_exile_card"]:
		assert_true(scopes_exercised.has(scope), "scope %s should be exercised" % scope)
	var event_totals: Dictionary = mechanics.get("event_totals", {})
	for key in [
		"capacity_lost",
		"cards_reclaimed",
		"cards_blinked",
		"cards_exiled",
		"cards_returned_from_exile",
		"exile_on_death_granted",
		"graveyard_triggers_resolved",
		"units_sacrificed",
	]:
		assert_greater(int(event_totals.get(key, 0)), 0, "probe should observe %s" % key)
	assert_eq(
		int(mechanics.get("abilities_measured", 0)),
		int(mechanics.get("abilities_total", -1)),
		"every content ability should be exercised"
	)


func test_reclamation_works_reclaims_and_moves_with_capacity_loss_and_processing_left() -> void:
	var content := _content()
	var engine := _new_engine(content, "industry", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_unit_id := _inject_to_hand(engine, 0, _filler_unit("test_ind_unit", "industry"))
	var process_action := _find_legal_for(engine, 0, "process_card", own_unit_id)
	assert_false(process_action.is_empty(), "processing a unit should be legal")
	_submit_legal(engine, process_action)
	assert_true(p1["zones"]["processing_zone"].has(own_unit_id), "unit processed")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 11, "processing grants 1 industry capacity")
	var opp_processed := _inject_processed(engine, 1, _filler_unit("test_mil_unit", "military"), "military")
	assert_eq(int(p2["resources"]["military"]["capacity"]), 11, "seeded opponent processed card")
	var works_id := _inject_to_hand(engine, 0, _card_runtime(content, "ind_card_11"))
	var deploy_action := _find_legal_for(engine, 0, "deploy_infrastructure", works_id)
	assert_false(deploy_action.is_empty(), "Reclamation Works should be deployable")
	_submit_legal(engine, deploy_action)
	assert_true(p1["zones"]["battlefield"].has(works_id), "Reclamation Works on battlefield")
	var p1_hand_before: int = p1["zones"]["hand"].size()
	var p1_deck_before: int = p1["zones"]["deck"].size()
	var p2_hand_before: int = p2["zones"]["hand"].size()
	var activate := _find_activate(engine, 0, works_id, 1, opp_processed)
	assert_false(activate.is_empty(), "activated ability should target opposing processed card")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, activate)
	_drain_pending(engine)
	var events := _events_since(engine, baseline)
	assert_true(p1["zones"]["hand"].has(own_unit_id), "reclaimed own processed card in hand")
	assert_false(p1["zones"]["processing_zone"].has(own_unit_id), "own processing zone empty")
	assert_true(p2["zones"]["hand"].has(opp_processed), "moved opposing processed card to owner hand")
	assert_false(p2["zones"]["processing_zone"].has(opp_processed), "opponent processing zone empty")
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 10, "leaving processing removes 1 industry capacity")
	assert_eq(int(p2["resources"]["military"]["capacity"]), 10, "moving removes 1 military capacity")
	assert_true(int(p1["resources"]["industry"]["available"]) <= 10, "available clamps to new capacity")
	assert_eq(str(engine.state.card_instances[str(own_unit_id)].get("processed_faction", "x")), "")
	assert_eq(str(engine.state.card_instances[str(opp_processed)].get("processed_faction", "x")), "")
	assert_eq(
		p1["zones"]["hand"].size(), p1_hand_before + 3, "reclaimed card + activated draw + processing_left trigger draw"
	)
	assert_eq(p1["zones"]["deck"].size(), p1_deck_before - 2, "two draws come from deck")
	assert_eq(p2["zones"]["hand"].size(), p2_hand_before + 1, "opponent only gains the moved card")
	assert_eq(_count_events(events, "resource_capacity_lost"), 2, "both processing exits lose capacity")
	assert_eq(_count_events(events, "card_reclaimed"), 2, "both moved cards emit card_reclaimed")
	assert_true(
		_has_resolved_trigger(events, works_id, "processing_left"),
		"Reclamation Works should draw from its own processing_left trigger"
	)
	var trigger_event := _first_event(events, "ability_trigger_resolved")
	assert_false(trigger_event.is_empty())
	assert_true(_find_activate(engine, 0, works_id, 1, -1).is_empty(), "activated ability is once per turn")


func test_withdraw_and_fire_blinks_friendly_unit_and_damages_opposing_units() -> void:
	var content := _content()
	var engine := _new_engine(content, "military", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_id := _inject_battlefield(engine, 0, _filler_unit("test_ally", "military", 2, 2), true)
	var own_card: Dictionary = engine.state.card_instances[str(own_id)]
	own_card["damage"] = 1
	own_card["pinned"] = true
	own_card["committed"] = true
	own_card["ready"] = false
	own_card["summoning_sick"] = true
	var opp_id := _inject_battlefield(engine, 1, _filler_unit("test_enemy", "military", 2, 2), true)
	var dir_id := _inject_to_hand(engine, 0, _card_runtime(content, "mil_card_11"))
	var play := _find_directive_play(engine, 0, dir_id, own_id)
	assert_false(play.is_empty(), "Withdraw and Fire should target a friendly unit")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, play)
	_drain_pending(engine)
	var events := _events_since(engine, baseline)
	assert_true(p1["zones"]["battlefield"].has(own_id), "blinked unit stays on battlefield")
	assert_false(p1["zones"]["exile"].has(own_id), "blinked unit does not remain exiled")
	assert_false(p1["zones"]["graveyard"].has(own_id), "blink is not destruction")
	assert_true(bool(own_card.get("ready", false)), "blinked unit returns ready")
	assert_true(bool(own_card.get("summoning_sick", false)), "blinked unit returns summoning sick")
	assert_eq(int(own_card.get("damage", -1)), 0, "blink clears damage")
	assert_false(bool(own_card.get("committed", true)), "blink clears committed")
	assert_false(own_card.has("pinned"), "blink clears Pin")
	assert_false(p2["zones"]["battlefield"].has(opp_id), "opposing 2/2 unit dies to 2 damage")
	assert_true(p2["zones"]["graveyard"].has(opp_id), "destroyed opposing unit enters graveyard")
	var exiled := _first_event(events, "card_exiled")
	assert_eq(str((exiled.get("payload", {}) as Dictionary).get("reason", "")), "blink")
	assert_eq(_count_events(events, "card_returned_from_exile"), 1, "blink returns through Exile")
	var deployed := _first_event(events, "unit_deployed")
	assert_eq(
		str((deployed.get("payload", {}) as Dictionary).get("via", "")),
		"blink",
		"blink emits a unit_deployed event with via blink"
	)
	assert_eq(_count_events(events, "unit_destroyed"), 1, "only the opposing unit was destroyed")


func test_probate_executor_triggers_from_graveyard_for_another_card_once_per_turn() -> void:
	var content := _content()
	var engine := _new_engine(content, "commerce", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var executor_id := _inject_battlefield(engine, 0, _card_runtime(content, "com_card_11"), true)
	var hand_before: int = p1["zones"]["hand"].size()
	var deck_before: int = p1["zones"]["deck"].size()
	var self_events: Array = []
	var self_destroy := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
		{},
		self_events,
		{"instance_id": executor_id}
	)
	assert_true(self_destroy.get("ok", false), "destroying Probate Executor should succeed")
	assert_true(p1["zones"]["graveyard"].has(executor_id), "Probate Executor is in its owner's graveyard")
	assert_eq(p1["zones"]["hand"].size(), hand_before, "own graveyard entry must not trigger another_card")
	assert_eq(p1["zones"]["deck"].size(), deck_before, "no draw for own graveyard entry")
	var victim_one := _inject_battlefield(engine, 0, _filler_unit("victim_one", "commerce"), true)
	var hand_one: int = p1["zones"]["hand"].size()
	var deck_one: int = p1["zones"]["deck"].size()
	var one_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
		{},
		one_events,
		{"instance_id": victim_one}
	)
	assert_true(p1["zones"]["graveyard"].has(victim_one), "another card enters the graveyard")
	assert_eq(p1["zones"]["hand"].size(), hand_one + 1, "graveyard-source trigger draws a card")
	assert_eq(p1["zones"]["deck"].size(), deck_one - 1, "draw comes from the deck")
	assert_true(
		_has_resolved_trigger(one_events, executor_id, "card_entered_graveyard"),
		"card_entered_graveyard resolves from the graveyard"
	)
	var resolved := _first_event(one_events, "ability_trigger_resolved")
	assert_eq(
		str((resolved.get("payload", {}) as Dictionary).get("source_zone", "")),
		"graveyard",
		"resolved trigger records graveyard source zone"
	)
	var victim_two := _inject_battlefield(engine, 0, _filler_unit("victim_two", "commerce"), true)
	var hand_two: int = p1["zones"]["hand"].size()
	var two_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
		{},
		two_events,
		{"instance_id": victim_two}
	)
	assert_true(p1["zones"]["graveyard"].has(victim_two))
	assert_eq(p1["zones"]["hand"].size(), hand_two, "once per turn prevents a second trigger draw")
	assert_false(
		_has_resolved_trigger(two_events, executor_id, "card_entered_graveyard"),
		"second trigger is suppressed for the turn"
	)


func test_writ_of_exile_is_playable_with_empty_own_exile_and_optional_return() -> void:
	var content := _content()
	var engine := _new_engine(content, "government", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(p1["zones"]["exile"].size(), 0, "own exile starts empty")
	var opp_unit := _inject_battlefield(engine, 1, _filler_unit("test_opp_unit", "military", 2, 2), true)
	var dir_id := _inject_to_hand(engine, 0, _card_runtime(content, "gov_card_11"))
	var hand_before: int = p1["zones"]["hand"].size()
	var play := _find_directive_play(engine, 0, dir_id, opp_unit)
	assert_false(play.is_empty(), "Writ of Exile must be playable with an empty own Exile")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, play)
	_drain_pending(engine)
	var events := _events_since(engine, baseline)
	assert_true(p2["zones"]["exile"].has(opp_unit), "opposing unit is exiled")
	assert_false(p2["zones"]["battlefield"].has(opp_unit), "opposing unit leaves battlefield")
	assert_eq(p1["zones"]["exile"].size(), 0, "own exile remains empty")
	assert_eq(p1["zones"]["hand"].size(), hand_before - 1, "no cards returned from empty own exile")
	assert_true(p1["zones"]["graveyard"].has(dir_id), "Writ of Exile is spent to the graveyard")
	assert_eq(_count_events(events, "card_exiled"), 1, "one opposing permanent exiled")
	assert_eq(_count_events(events, "card_returned_from_exile"), 0, "empty optional return resolves with no events")


func test_writ_of_exile_exiles_opponent_permanent_and_returns_own_exile() -> void:
	var content := _content()
	var engine := _new_engine(content, "government", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var own_exiled := _inject_exile(engine, 0, _filler_unit("test_exiled_ally", "government", 1, 1))
	var opp_unit := _inject_battlefield(engine, 1, _filler_unit("test_opp_unit", "military", 2, 2), true)
	var dir_id := _inject_to_hand(engine, 0, _card_runtime(content, "gov_card_11"))
	var play := _find_directive_play(engine, 0, dir_id, opp_unit)
	assert_false(play.is_empty(), "Writ of Exile should target an opposing permanent")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, play)
	_drain_pending(engine)
	var events := _events_since(engine, baseline)
	assert_false(p2["zones"]["battlefield"].has(opp_unit), "opposing unit leaves battlefield")
	assert_true(p2["zones"]["exile"].has(opp_unit), "opposing unit is exiled")
	assert_false(p2["zones"]["graveyard"].has(opp_unit), "exile is not destruction")
	assert_false(p2["zones"]["hand"].has(opp_unit), "exiled unit is not in hand")
	assert_eq(str(engine.state.card_instances[str(opp_unit)].get("zone", "")), "exile")
	assert_eq(_count_events(events, "unit_destroyed"), 0, "exiling emits no destruction event")
	assert_eq(_count_events(events, "card_exiled"), 1, "one card exiled")
	assert_false(p1["zones"]["exile"].has(own_exiled), "own exiled card leaves exile")
	assert_true(p1["zones"]["hand"].has(own_exiled), "own exiled card returns to hand")
	var returned := _first_event(events, "card_returned_from_exile")
	assert_eq(str((returned.get("payload", {}) as Dictionary).get("reason", "")), "return_from_exile")
	assert_false((returned.get("payload", {}) as Dictionary).is_empty())
	# Exiled cards are not available to Graveyard recovery or hand effects.
	var p2_grave_before: int = p2["zones"]["graveyard"].size()
	var recovery_events: Array = []
	var recovery_result := EffectExecutorScript.apply_effect(
		engine, 1, {"op": "recover_unit", "count": 1}, {}, recovery_events
	)
	assert_true(recovery_result.get("ok", false), "recover_unit resolves with no legal card")
	assert_eq(p2["zones"]["graveyard"].size(), p2_grave_before, "recovery did not add to graveyard")
	assert_true(p2["zones"]["exile"].has(opp_unit), "exiled card cannot be recovered from Exile")
	assert_false(p2["zones"]["hand"].has(opp_unit), "exiled card cannot be recovered to hand")
	var return_events: Array = []
	var invalid_return := EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "return_from_exile", "target": {"scope": "own_exile_card"}},
		{},
		return_events,
		{"instance_id": opp_unit}
	)
	assert_false(bool(invalid_return.get("ok", true)), "only the owner can return their exiled card")
	assert_eq(str(invalid_return.get("error", "")), "INVALID_TARGET")
	assert_true(p2["zones"]["exile"].has(opp_unit), "failed return leaves card exiled")


func test_continuity_bunker_grants_exile_on_death_while_source_remains() -> void:
	var content := _content()
	var engine := _new_engine(content, "government", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var bunker_id := _inject_to_hand(engine, 0, _card_runtime(content, "gov_card_12"))
	var deploy_action := _find_legal_for(engine, 0, "deploy_infrastructure", bunker_id)
	assert_false(deploy_action.is_empty(), "Continuity Bunker should be deployable")
	_submit_legal(engine, deploy_action)
	assert_true(p1["zones"]["battlefield"].has(bunker_id), "bunker on battlefield")
	var ward_target := _inject_battlefield(engine, 0, _filler_unit("test_warded_unit", "government", 2, 2), true)
	var activate := _find_activate(engine, 0, bunker_id, 0, ward_target)
	assert_false(activate.is_empty(), "bunker ability should target a friendly permanent")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, activate)
	_drain_pending(engine)
	var grant_events := _events_since(engine, baseline)
	var granted := _first_event(grant_events, "exile_on_death_granted")
	assert_false(granted.is_empty(), "exile_on_death should be granted")
	var payload: Dictionary = granted.get("payload", {})
	assert_eq(int(payload.get("target_instance_id", -1)), ward_target)
	assert_eq(str(payload.get("duration", "")), "while_source")
	assert_true(_find_activate(engine, 0, bunker_id, 0, -1).is_empty(), "bunker ability is once per turn")
	var destroy_events: Array = []
	EffectExecutorScript.apply_effect(
		engine,
		0,
		{"op": "destroy_permanent", "target": {"scope": "any_permanent"}},
		{},
		destroy_events,
		{"instance_id": ward_target}
	)
	assert_true(p1["zones"]["exile"].has(ward_target), "warded unit is exiled instead of destroyed")
	assert_false(p1["zones"]["graveyard"].has(ward_target), "warded unit never reaches Graveyard")
	assert_false(p1["zones"]["battlefield"].has(ward_target), "warded unit leaves battlefield")
	assert_eq(_count_events(destroy_events, "unit_destroyed"), 0, "exile_on_death suppresses destruction")
	assert_true(_first_event(destroy_events, "card_exiled").size() > 0, "warded unit is exiled")


func test_bone_broker_sacrifices_with_triggers_and_conditions() -> void:
	var content := _content()
	var engine := _new_engine(content, "underworld", "military")
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var broker_id := _inject_to_hand(engine, 0, _card_runtime(content, "und_card_11"))
	var deploy_action := _find_legal_for(engine, 0, "deploy_unit", broker_id)
	assert_false(deploy_action.is_empty(), "Bone Broker should be deployable")
	_submit_legal(engine, deploy_action)
	assert_true(p1["zones"]["battlefield"].has(broker_id), "Bone Broker on battlefield")
	var victim := _inject_battlefield(engine, 0, _filler_unit("test_victim", "underworld", 1, 1), true)
	var hand_before: int = p1["zones"]["hand"].size()
	var deck_before: int = p1["zones"]["deck"].size()
	var life_before: int = int(p2.get("life", 0))
	var activate := _find_activate(engine, 0, broker_id, 0, victim)
	assert_false(activate.is_empty(), "Bone Broker should target another friendly permanent")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, activate)
	_drain_pending(engine)
	var events := _events_since(engine, baseline)
	assert_true(p1["zones"]["graveyard"].has(victim), "non-token sacrifice enters Graveyard")
	assert_false(p1["zones"]["battlefield"].has(victim), "sacrificed unit leaves battlefield")
	assert_eq(_count_events(events, "unit_sacrificed"), 1, "one unit_sacrificed event")
	assert_eq(_count_events(events, "unit_destroyed"), 0, "sacrifice is not destruction")
	assert_eq(_count_events(events, "permanent_destroyed"), 0, "no permanent_destroyed event")
	assert_eq(int(p2.get("life", 0)), life_before - 1, "Blood Tithe drains each opponent for 1")
	assert_eq(p1["zones"]["hand"].size(), hand_before + 3, "activated draw 2 plus Grave Offering draw 1")
	assert_eq(p1["zones"]["deck"].size(), deck_before - 3, "draws come from deck")
	assert_true(_has_resolved_trigger(events, broker_id, "unit_sacrificed"), "unit_sacrificed trigger resolves")
	assert_true(
		_has_resolved_trigger(events, broker_id, "permanent_sacrificed"), "permanent_sacrificed trigger resolves"
	)
	# Token sacrifice is filtered by sacrificed_nontoken on both triggers.
	var token_engine := _new_engine(content, "underworld", "military")
	_start_to_development(token_engine)
	_set_resources(token_engine, 0, 10)
	_set_resources(token_engine, 1, 10)
	var tp1: Dictionary = token_engine.state.get_player(0)
	var tp2: Dictionary = token_engine.state.get_player(1)
	var token_broker := _inject_battlefield(token_engine, 0, _card_runtime(content, "und_card_11"), true)
	var token_id := TokenHelperScript.create_token(token_engine, 0, "ind_worker_token")
	assert_true(token_id > 0, "worker token created")
	var token_hand_before: int = tp1["zones"]["hand"].size()
	var token_life_before: int = int(tp2.get("life", 0))
	var token_activate := _find_activate(token_engine, 0, token_broker, 0, token_id)
	assert_false(token_activate.is_empty(), "Bone Broker should be able to sacrifice a token")
	var token_baseline: int = token_engine.event_log.size()
	_submit_legal(token_engine, token_activate)
	_drain_pending(token_engine)
	var token_events := _events_since(token_engine, token_baseline)
	assert_false(tp1["zones"]["battlefield"].has(token_id), "token sacrificed leaves battlefield")
	assert_false(tp1["zones"]["graveyard"].has(token_id), "token does not enter Graveyard")
	assert_false(token_engine.state.card_instances.has(str(token_id)), "token instance is erased")
	assert_eq(_count_events(token_events, "unit_sacrificed"), 1, "token sacrifice emits unit_sacrificed")
	assert_eq(int(tp2.get("life", 0)), token_life_before, "condition filters token sacrifice drain")
	assert_eq(tp1["zones"]["hand"].size(), token_hand_before + 2, "only activated draw 2 resolves for token")
	assert_false(
		_has_resolved_trigger(token_events, token_broker, "unit_sacrificed"),
		"unit_sacrificed trigger filtered for token"
	)
	assert_false(
		_has_resolved_trigger(token_events, token_broker, "permanent_sacrificed"),
		"permanent_sacrificed trigger filtered for token"
	)


func test_bone_broker_leader_sacrifice_triggers_leader_and_permanent_events() -> void:
	var content := _content()
	var leader_runtime := ContentRuntimeScript.leader_def_to_runtime(
		content["leaders_by_id"]["und_leader_2"], content.get("keywords_by_id", {})
	)
	var engine := _new_engine(content, "underworld", "military", {"leader_config": leader_runtime})
	_start_to_development(engine)
	_set_resources(engine, 0, 10)
	_set_resources(engine, 1, 10)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var deploy_leader := {}
	for raw in LegalActionsScript.list_legal_actions(engine):
		if (
			raw is Dictionary
			and str((raw as Dictionary).get("type", "")) == "deploy_leader"
			and int((raw as Dictionary).get("actor", -1)) == 0
		):
			deploy_leader = raw
			break
	assert_false(deploy_leader.is_empty(), "Underworld Leader should be deployable")
	_submit_legal(engine, deploy_leader)
	var leader_id := int(p1["leader"].get("instance_id", -1))
	assert_true(p1["zones"]["battlefield"].has(leader_id), "Leader deployed")
	var broker_id := _inject_battlefield(engine, 0, _card_runtime(content, "und_card_11"), true)
	var hand_before: int = p1["zones"]["hand"].size()
	var deck_before: int = p1["zones"]["deck"].size()
	var life_before: int = int(p2.get("life", 0))
	var activate := _find_activate(engine, 0, broker_id, 0, leader_id)
	assert_false(activate.is_empty(), "Bone Broker should be able to sacrifice a friendly Leader")
	var baseline: int = engine.event_log.size()
	_submit_legal(engine, activate)
	_drain_pending(engine)
	var events := _events_since(engine, baseline)
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "sacrificed Leader returns to Leader Zone")
	assert_false(p1["zones"]["battlefield"].has(leader_id), "Leader left battlefield")
	assert_false(p1["zones"]["graveyard"].has(leader_id), "Leader does not enter Graveyard")
	assert_eq(int(p1["leader"].get("tax_generic", 0)), 2, "sacrificed Leader tax increases by 2")
	assert_eq(_count_events(events, "leader_left_battlefield"), 1, "leader_left_battlefield emitted")
	assert_eq(_count_events(events, "leader_destroyed"), 0, "sacrifice is not leader destruction")
	var left := _first_event(events, "leader_left_battlefield")
	assert_eq(str((left.get("payload", {}) as Dictionary).get("reason", "")), "sacrificed")
	assert_eq(int(p2.get("life", 0)), life_before - 2, "Crowned Sacrifice drains for 2")
	assert_eq(p1["zones"]["hand"].size(), hand_before + 3, "activated draw 2 plus Grave Offering draw 1")
	assert_eq(p1["zones"]["deck"].size(), deck_before - 3, "draws come from deck")
	assert_true(_has_resolved_trigger(events, broker_id, "leader_sacrificed"), "leader_sacrificed trigger resolves")
	assert_true(
		_has_resolved_trigger(events, broker_id, "permanent_sacrificed"),
		"permanent_sacrificed trigger resolves for Leader sacrifice"
	)
