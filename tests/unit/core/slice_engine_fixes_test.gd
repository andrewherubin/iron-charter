extends "res://tests/framework/test_case.gd"
## RESET-31 slice engine gap fixes: component-cost `pay_cost`/AST `may`
## (Assemble Exert, Buyout sacrifice), ContentRuntime selector filter parameter
## propagation (Warrant power cap and all launch filter params), and
## CounterOps.move_counter direction/up_to/choice semantics for Refit.

const Fixture = preload("res://tests/unit/core/vertical_slice_fixture.gd")
const SelectorFixture = preload("res://tests/unit/core/selector_test_fixture.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func _events_of_type(events: Array, event_type: String) -> Array:
	var out: Array = []
	for raw in events:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			out.append(raw)
	return out


func _count_events_since(engine, start_index: int, event_type: String) -> int:
	var count := 0
	for raw in engine.event_log.slice(start_index):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			count += 1
	return count


func _answer_actions(engine) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "answer_decision":
			out.append(raw)
	return out


func _submit_answer(engine, decision_id: int, response: Dictionary, seat: int = 0) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": seat,
				"type": "answer_decision",
				"payload": {"decision_id": decision_id, "response": response},
			}
		)
	)


func _answer_with_response(engine, response: Dictionary, seat: int = 0) -> Dictionary:
	for raw in _answer_actions(engine):
		var action: Dictionary = raw
		if int(action.get("actor", -1)) != seat:
			continue
		var payload: Dictionary = action.get("payload", {})
		if JSON.stringify(payload.get("response", {})) == JSON.stringify(response):
			return Fixture._submit_legal(engine, action)
	return {}


func _declare_attack(engine, attacker: int) -> Dictionary:
	return (
		Fixture
		. _act(
			engine,
			0,
			"declare_attackers",
			{"attackers": [{"instance_id": attacker, "target_seat": 1}]},
		)
	)


func _literal_keyword_runtime(
	slice: Dictionary, keyword_id: String, params: Dictionary, card_id: String, power: int = 2, toughness: int = 2
) -> Dictionary:
	var keyword_def: Dictionary = slice["keywords_by_id"][keyword_id]
	var ability: Dictionary = ContentRuntimeScript.expand_v2_keyword_template(keyword_def, params)[0]
	ability["keyword_id"] = keyword_id
	var card_def := {
		"schema_version": 2,
		"id": card_id,
		"name": card_id,
		"type": "unit",
		"factions": ["government"],
		"tier": "tier_1",
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": power, "toughness": toughness},
		"rules_text": keyword_id,
		"abilities": [ability],
		"keywords": [{"id": keyword_id, "params": params}],
		"keyword_expansion": "literal",
	}
	return ContentRuntimeScript.card_def_to_runtime(card_def, slice["keywords_by_id"])


func test_assemble_literal_runtime_pay_decline_commit_and_auto_decline() -> void:
	var slice := Fixture._load_slice()
	var runtime := Fixture._card_runtime(slice, "ind_u_line_crew")
	var engine = Fixture._new_engine(slice, {"p1_faction": "industry", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "assemble test reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var crew_iid := Fixture._find_in_hand(engine, 0, "ind_u_line_crew")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", crew_iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "line crew deploys")
	assert_true(engine.state.pending_decisions.is_empty(), "Refit auto-skips with no counters and no other unit")
	var crew_card: Dictionary = engine.state.card_instances[str(crew_iid)]
	Fixture._force_ready(engine, crew_iid)
	var trigger_events: Array = []
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, trigger_events)
	var decision := DecisionManager.active(engine)
	assert_eq(str(decision.get("kind", "")), "pay_cost", "Assemble opens a component-cost pay_cost decision")
	var decision_cost: Array = decision.get("cost", [])
	assert_true(not decision_cost.is_empty(), "pay_cost decision carries component cost")
	assert_eq(str((decision_cost[0] as Dictionary).get("type", "")), "commit", "Assemble cost is commit/Exert")
	assert_true(bool((decision.get("cost_offer", {}) as Dictionary).get("payable", false)), "Exert offer is payable")
	var opponent_decisions: Array = engine.get_player_view(1).get("pending_decisions", [])
	assert_eq(opponent_decisions.size(), 1, "opponent sees pending decision marker")
	var opponent_marker: Dictionary = opponent_decisions[0]
	assert_eq(str(opponent_marker.get("kind", "")), "pay_cost", "opponent sees only decision kind")
	assert_false(opponent_marker.has("cost"), "opponent view redacts component cost")
	assert_false(opponent_marker.has("cost_offer"), "opponent view redacts payment offer")
	var invalid_payment := _submit_answer(
		engine, int(decision.get("decision_id", 0)), {"pay": true, "payment_index": 5}
	)
	assert_false(bool(invalid_payment.get("ok", true)), "invalid payment selection is rejected")
	assert_false(bool(crew_card.get("committed", false)), "rejected payment does not commit")
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 0, "rejected payment makes no tokens")
	assert_eq(
		str(DecisionManager.active(engine).get("kind", "")), "pay_cost", "decision remains pending after rejection"
	)
	var decline := Fixture._drain_pending(engine, {"pay": false})
	assert_true(decline.has("decision:pay_cost"), "Assemble pay_cost decision answered decline")
	assert_false(bool(crew_card.get("committed", false)), "declining Assemble leaves unit ready")
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 0, "declined Assemble creates no tokens")
	assert_eq(_count_events_since(engine, 0, "unit_committed"), 0, "declined Assemble pays no Exert")
	assert_eq(_count_events_since(engine, 0, "ability_trigger_failed"), 0, "declined Assemble does not fail")
	assert_true(engine.state.pending_decisions.is_empty(), "decline resolves the decision")
	# Deterministic AI default answers the pay_cost decision; explicit pay commits and creates a Citizen.
	trigger_events.clear()
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, trigger_events)
	var pay_decision := DecisionManager.active(engine)
	assert_eq(str(pay_decision.get("kind", "")), "pay_cost", "second Assemble trigger offers pay_cost")
	var legal := LegalActionsScript.list_legal_actions(engine)
	var view: Dictionary = engine.get_player_view(0)
	var ai_action := HeuristicBotScript.choose_action(view, legal, 0)
	var ai_repeat := HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(ai_action.get("type", "")), "answer_decision", "AI answers pay_cost decision")
	assert_eq(JSON.stringify(ai_action), JSON.stringify(ai_repeat), "AI pay_cost default response is deterministic")
	var pay_start: int = int(engine.event_log.size())
	var paid_result := _submit_answer(engine, int(pay_decision.get("decision_id", 0)), {"pay": true})
	assert_true(bool(paid_result.get("ok", false)), "paying Assemble succeeds")
	Fixture._drain_pending(engine)
	assert_true(bool(crew_card.get("committed", false)), "Assemble Exert commits the unit")
	assert_false(bool(crew_card.get("ready", true)), "committed unit is not ready")
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "Assemble 1 creates one Citizen")
	var committed_events := _events_of_type(engine.event_log.slice(pay_start), "unit_committed")
	assert_eq(committed_events.size(), 1, "Assemble Exert emits unit_committed once")
	var committed_payload: Dictionary = (committed_events[0] as Dictionary).get("payload", {})
	assert_eq(str((committed_payload.get("context", {}) as Dictionary).get("reason", "")), "exert", "commit reason")
	assert_eq(_count_events_since(engine, 0, "ability_trigger_failed"), 0, "paid Assemble does not fail")
	# Already committed: commit cost is unpayable and auto-declines without a prompt.
	var tokens_before := Fixture._count_battlefield_cards(engine, 0, "citizen_token")
	var auto_events: Array = []
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, auto_events)
	assert_true(engine.state.pending_decisions.is_empty(), "committed unit auto-declines Assemble")
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), tokens_before, "no tokens on auto-decline")
	assert_eq(_count_events_since(engine, 0, "ability_trigger_failed"), 0, "auto-decline does not fail trigger")


func test_buyout_literal_runtime_pay_decline_payments_and_auto_skip() -> void:
	var slice := Fixture._load_slice()
	var runtime := Fixture._card_runtime(slice, "com_u_collection_agent")
	var engine = Fixture._new_engine(slice, {"p1_faction": "commerce", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "buyout decline test reaches development")
	Fixture._give_resources(engine, 0, "commerce")
	var victim := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_victim", "commerce", 1, 1), true, false
	)
	var log_start: int = int(engine.event_log.size())
	var agent_iid := Fixture._find_in_hand(engine, 0, "com_u_collection_agent")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", agent_iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "collection agent deploys")
	var decision := DecisionManager.active(engine)
	assert_eq(str(decision.get("kind", "")), "pay_cost", "Buyout opens pay_cost decision")
	var cost: Array = decision.get("cost", [])
	assert_eq(str((cost[0] as Dictionary).get("type", "")), "sacrifice", "Buyout cost is sacrifice")
	var payments: Array = (decision.get("cost_offer", {}) as Dictionary).get("payments", [])
	assert_eq(payments.size(), 1, "Buyout offers the legal sacrifice payment")
	Fixture._drain_pending(engine, {"pay": false})
	assert_true(engine.state.card_instances.has(str(victim)), "declined Buyout does not sacrifice")
	var agent_card: Dictionary = engine.state.card_instances[str(agent_iid)]
	assert_eq(DerivedState.get_card_counter(agent_card, "+1/+1"), 0, "declined Buyout adds no counters")
	assert_eq(_count_events_since(engine, log_start, "unit_sacrificed"), 0, "declined Buyout emits no sacrifice")
	assert_eq(_count_events_since(engine, log_start, "ability_trigger_failed"), 0, "declined Buyout does not fail")
	# Pay with multiple friendly targets: deterministic default picks the first legal payment.
	var engine2 = Fixture._new_engine(slice, {"p1_faction": "commerce", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine2), "buyout pay test reaches development")
	Fixture._give_resources(engine2, 0, "commerce")
	var victim_a := Fixture._spawn_on_battlefield(
		engine2, 0, Fixture._unit_runtime("victim_a", "commerce", 1, 1), true, false
	)
	var victim_b := Fixture._spawn_on_battlefield(
		engine2, 0, Fixture._unit_runtime("victim_b", "commerce", 1, 1), true, false
	)
	var pay_log_start: int = int(engine2.event_log.size())
	var agent2_iid := Fixture._find_in_hand(engine2, 0, "com_u_collection_agent")
	var deploy2 := Fixture._find_legal_card_action(engine2, "deploy_unit", agent2_iid)
	assert_true(bool(Fixture._submit_legal(engine2, deploy2).get("ok", false)), "collection agent deploys (pay)")
	var decision2 := DecisionManager.active(engine2)
	var payments2: Array = (decision2.get("cost_offer", {}) as Dictionary).get("payments", [])
	assert_eq(payments2.size(), 2, "two friendly units produce two sacrifice payment options")
	Fixture._drain_pending(engine2, {"pay": true})
	var agent2_card: Dictionary = engine2.state.card_instances[str(agent2_iid)]
	assert_eq(DerivedState.get_card_counter(agent2_card, "+1/+1"), 1, "paid Buyout puts one +1/+1 counter on self")
	assert_eq(int(agent2_card.get("power", 0)), 3, "Buyout counter raises derived power to 3")
	assert_eq(int(agent2_card.get("toughness", 0)), 3, "Buyout counter raises derived toughness to 3")
	var sacrificed_a := str(engine2.state.card_instances[str(victim_a)].get("zone", "")) == "graveyard"
	var sacrificed_b := str(engine2.state.card_instances[str(victim_b)].get("zone", "")) == "graveyard"
	assert_true(sacrificed_a or sacrificed_b, "one friendly unit is sacrificed")
	assert_true(not (sacrificed_a and sacrificed_b), "only one friendly unit is sacrificed")
	assert_eq(str(engine2.state.card_instances[str(victim_a)].get("zone", "")), "graveyard", "lowest-id victim chosen")
	assert_eq(_count_events_since(engine2, pay_log_start, "unit_sacrificed"), 1, "Buyout emits unit_sacrificed")
	assert_eq(_count_events_since(engine2, pay_log_start, "unit_destroyed"), 0, "sacrifice is not destruction")
	assert_eq(_count_events_since(engine2, pay_log_start, "counter_added"), 1, "Buyout emits counter_added")
	assert_eq(_count_events_since(engine2, pay_log_start, "ability_trigger_failed"), 0, "paid Buyout resolves cleanly")
	# No other friendly unit: auto-skip with no prompt and no mutation.
	var engine3 = Fixture._new_engine(slice, {"p1_faction": "commerce", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine3), "buyout auto-skip test reaches development")
	Fixture._give_resources(engine3, 0, "commerce")
	var agent3_iid := Fixture._find_in_hand(engine3, 0, "com_u_collection_agent")
	var deploy3 := Fixture._find_legal_card_action(engine3, "deploy_unit", agent3_iid)
	assert_true(bool(Fixture._submit_legal(engine3, deploy3).get("ok", false)), "collection agent deploys (no target)")
	assert_true(engine3.state.pending_decisions.is_empty(), "Buyout auto-skips with no other friendly unit")
	var agent3_card: Dictionary = engine3.state.card_instances[str(agent3_iid)]
	assert_eq(DerivedState.get_card_counter(agent3_card, "+1/+1"), 0, "auto-skipped Buyout adds no counter")
	assert_eq(_count_events_since(engine3, 0, "ability_trigger_failed"), 0, "auto-skipped Buyout does not fail")


func test_component_cost_decline_does_not_consume_trigger_limit() -> void:
	var slice := Fixture._load_slice()
	var line_crew_runtime := Fixture._card_runtime(slice, "ind_u_line_crew")
	var assemble_ability: Dictionary = (line_crew_runtime.get("abilities", []) as Array)[0]
	assemble_ability = assemble_ability.duplicate(true)
	assemble_ability["limits"] = {"per_turn": 1, "scope": "source"}
	var unit_def := Fixture._unit_runtime("limited_assemble_unit", "industry", 2, 2)
	unit_def["abilities"] = [assemble_ability]
	var engine = Fixture._new_engine(slice, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine), "limited assemble reaches development")
	var iid := Fixture._spawn_on_battlefield(engine, 0, unit_def, true, false)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	assert_true(LimitsLedger.is_available(engine, 0, card, 0, assemble_ability), "limit starts available")
	var events: Array = []
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, events)
	assert_eq(str(DecisionManager.active(engine).get("kind", "")), "pay_cost", "first trigger offers pay_cost")
	Fixture._drain_pending(engine, {"pay": false})
	assert_true(LimitsLedger.is_available(engine, 0, card, 0, assemble_ability), "decline consumes no limit")
	events.clear()
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, events)
	assert_eq(str(DecisionManager.active(engine).get("kind", "")), "pay_cost", "declined trigger can fire again")
	Fixture._drain_pending(engine, {"pay": true})
	assert_false(LimitsLedger.is_available(engine, 0, card, 0, assemble_ability), "paid trigger consumes limit")
	events.clear()
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, events)
	assert_true(engine.state.pending_decisions.is_empty(), "limit blocks a second paid trigger")
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "only the paid trigger made tokens")


func test_content_runtime_preserves_selector_filter_params_into_runtime() -> void:
	var filters := [
		{"id": "power_lte", "params": {"n": 1}},
		{"id": "power_gte", "params": {"n": 3}},
		{"id": "toughness_lte", "params": {"n": 1}},
		{"id": "toughness_gte", "params": {"n": 4}},
		{"id": "has_counter", "params": {"counter": "+1/+1", "n": 1}},
	]
	var selectors: Dictionary = {}
	var effects: Array = []
	var filter_names := ["power_lte", "power_gte", "toughness_lte", "toughness_gte", "has_counter"]
	for i in range(filters.size()):
		var slot_name := str(filter_names[i])
		selectors[slot_name] = {
			"controller": "opposing",
			"zone": "battlefield",
			"kinds": ["unit"],
			"filters": [filters[i]],
			"count": 1,
		}
		effects.append({"op": "add_status", "status": "pinned", "selector": slot_name})
	selectors["player_debt_gte"] = {
		"controller": "any",
		"zone": "player",
		"kinds": ["player"],
		"filters": [{"id": "player_counter_gte", "params": {"player": "controller", "counter": "debt", "n": 2}}],
		"count": 1,
	}
	selectors["player_unit_count_gte"] = {
		"controller": "any",
		"zone": "player",
		"kinds": ["player"],
		"filters": [{"id": "unit_count_gte", "params": {"n": 3}}],
		"count": 1,
	}
	effects.append({"op": "add_status", "status": "pinned", "selector": "player_debt_gte"})
	effects.append({"op": "add_status", "status": "pinned", "selector": "player_unit_count_gte"})
	var directive_def := {
		"schema_version": 2,
		"id": "filter_param_directive",
		"name": "Filter Param Directive",
		"type": "directive",
		"factions": ["industry"],
		"tier": "tier_1",
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Filter params",
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Filter Params",
				"timing": "development",
				"selectors": selectors,
				"effects": effects,
			}
		],
	}
	var mapped_abilities: Array = ContentRuntimeScript.definition_abilities(directive_def, {})
	assert_eq(mapped_abilities.size(), 1, "mapped directive ability")
	var mapped_effects: Array = (mapped_abilities[0] as Dictionary).get("effects", [])
	assert_eq(mapped_effects.size(), effects.size(), "all mapped effects present")
	var fixture_engine = SelectorFixture.new_engine(2)
	var state = fixture_engine.state
	state.players[0]["debt"] = 2
	state.players[1]["debt"] = 1
	var enemy_big_tough_low: Dictionary = SelectorFixture.add_card(
		fixture_engine, 1, 700, "battlefield", {"power": 3, "toughness": 1, "counters": {"+1/+1": 1}}
	)
	var enemy_small_tough_high: Dictionary = SelectorFixture.add_card(
		fixture_engine, 1, 701, "battlefield", {"power": 1, "toughness": 4}
	)
	assert_true(not enemy_big_tough_low.is_empty() and not enemy_small_tough_high.is_empty(), "enemy units exist")
	SelectorFixture.add_card(fixture_engine, 0, 702, "battlefield", {})
	SelectorFixture.add_card(fixture_engine, 0, 703, "battlefield", {})
	SelectorFixture.add_card(fixture_engine, 0, 704, "battlefield", {})
	var expected_cards := {
		"power_lte": [701],
		"power_gte": [700],
		"toughness_lte": [700],
		"toughness_gte": [701],
		"has_counter": [700],
	}
	for i in range(filter_names.size()):
		var filter_name := str(filter_names[i])
		var effect: Dictionary = mapped_effects[i]
		var target: Dictionary = effect.get("target", {})
		var restrictions: Array = target.get("restrictions", [])
		assert_eq(restrictions, [filters[i]], "%s restriction keeps params" % filter_name)
		var selector := SelectorResolver.selector_from_legacy_scope(str(target.get("scope", "")), restrictions)
		var legal := SelectorResolver.legal_cards(state, 0, selector)
		assert_eq(legal, expected_cards[filter_name], "%s filters runtime cards correctly" % filter_name)
	var debt_effect: Dictionary = mapped_effects[filter_names.size()]
	var debt_target: Dictionary = debt_effect.get("target", {})
	assert_eq(
		(debt_target.get("restrictions", []) as Array)[0],
		selectors["player_debt_gte"]["filters"][0],
		"player_counter_gte restriction keeps params",
	)
	var debt_selector := SelectorResolver.selector_from_legacy_scope(
		str(debt_target.get("scope", "")), debt_target.get("restrictions", []), {}, true
	)
	assert_eq(SelectorResolver.legal_players(state, 0, debt_selector), [0], "player_counter_gte selects seat 0")
	var count_effect: Dictionary = mapped_effects[filter_names.size() + 1]
	var count_target: Dictionary = count_effect.get("target", {})
	assert_eq(
		(count_target.get("restrictions", []) as Array)[0],
		selectors["player_unit_count_gte"]["filters"][0],
		"unit_count_gte restriction keeps params",
	)
	var count_selector := SelectorResolver.selector_from_legacy_scope(
		str(count_target.get("scope", "")), count_target.get("restrictions", []), {}, true
	)
	assert_eq(SelectorResolver.legal_players(state, 0, count_selector), [0], "unit_count_gte selects seat 0")


func test_compiled_warrant_template_uses_power_lte_param_at_runtime() -> void:
	var slice := Fixture._load_slice()
	var warrant_runtime := _literal_keyword_runtime(slice, "warrant", {"n": 2}, "warrant_unit_2", 2, 2)
	var ability: Dictionary = (warrant_runtime.get("abilities", []) as Array)[0]
	var may_effect: Dictionary = (ability.get("effects", []) as Array)[0]
	var status_effect: Dictionary = (may_effect.get("then", []) as Array)[0] as Dictionary
	var restrictions: Array = (status_effect.get("target", {}) as Dictionary).get("restrictions", [])
	assert_eq(restrictions.size(), 1, "Warrant target carries one filter")
	assert_eq(str((restrictions[0] as Dictionary).get("id", "")), "power_lte", "Warrant filter id preserved")
	assert_eq(((restrictions[0] as Dictionary).get("params", {}) as Dictionary).get("n", -1), 2, "Warrant N preserved")
	var engine = Fixture._new_engine(slice, {"p1_faction": "government"})
	assert_true(Fixture._start_to_development(engine), "warrant test reaches development")
	var attacker := Fixture._spawn_on_battlefield(engine, 0, warrant_runtime, true, false)
	var low_enemy := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("low_enemy", "military", 2, 2), true, false
	)
	var high_enemy := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("high_enemy", "military", 3, 3), true, false
	)
	assert_true(Fixture._advance_to_combat(engine), "warrant test reaches combat")
	var log_start: int = int(engine.event_log.size())
	var attack := _declare_attack(engine, attacker)
	assert_true(bool(attack.get("ok", false)), "warrant attacker declares")
	assert_eq(str(DecisionManager.active(engine).get("kind", "")), "confirm", "Warrant optional may prompts")
	Fixture._drain_pending(engine, {"confirm": true})
	assert_true(
		DerivedState.has_status(engine.state.card_instances[str(low_enemy)], DerivedState.STATUS_PINNED),
		"power <= N enemy is pinned",
	)
	assert_false(
		DerivedState.has_status(engine.state.card_instances[str(high_enemy)], DerivedState.STATUS_PINNED),
		"enemy above N is not a legal Warrant target",
	)
	assert_eq(_count_events_since(engine, log_start, "ability_trigger_failed"), 0, "Warrant resolves cleanly")
	# No legal target under the power cap: optional may auto-skips without a prompt.
	var engine2 = Fixture._new_engine(slice, {"p1_faction": "government"})
	assert_true(Fixture._start_to_development(engine2), "warrant skip test reaches development")
	var attacker2 := Fixture._spawn_on_battlefield(engine2, 0, warrant_runtime, true, false)
	var only_high := Fixture._spawn_on_battlefield(
		engine2, 1, Fixture._unit_runtime("only_high", "military", 3, 3), true, false
	)
	assert_true(Fixture._advance_to_combat(engine2), "warrant skip test reaches combat")
	var skip_log_start: int = int(engine2.event_log.size())
	var attack2 := _declare_attack(engine2, attacker2)
	assert_true(bool(attack2.get("ok", false)), "warrant attacker declares (no legal target)")
	assert_true(engine2.state.pending_decisions.is_empty(), "Warrant auto-skips when no legal target")
	assert_false(
		DerivedState.has_status(engine2.state.card_instances[str(only_high)], DerivedState.STATUS_PINNED),
		"no pin applied on auto-skip",
	)
	assert_eq(_count_events_since(engine2, skip_log_start, "ability_trigger_failed"), 0, "Warrant skip clean")


func test_move_counter_direction_up_to_events_and_derived_stats() -> void:
	var slice := Fixture._load_slice()
	var engine = Fixture._new_engine(slice, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine), "move_counter test reaches development")
	var unit_a := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_a", "industry", 2, 2), true, false
	)
	var unit_b := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_b", "industry", 1, 1), true, false
	)
	var card_a: Dictionary = engine.state.card_instances[str(unit_a)]
	var card_b: Dictionary = engine.state.card_instances[str(unit_b)]
	var setup_events: Array = []
	DerivedState.add_card_counter(engine, card_a, "+1/+1", 3, setup_events, {"reason": "setup"})
	StatEffects.recompute(engine)
	var events: Array = []
	var moved := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{
				"op": "move_counter",
				"counter": "+1/+1",
				"amount": 2,
				"up_to": true,
				"direction": "source_to_destination",
			},
			{},
			events,
			{"source_instance_id": unit_a, "destination_instance_id": unit_b},
		)
	)
	assert_true(bool(moved.get("ok", false)), "capped move succeeds")
	assert_eq(int(moved.get("moved", -1)), 2, "up_to caps at N")
	assert_eq(DerivedState.get_card_counter(card_a, "+1/+1"), 1, "source keeps remaining counters")
	assert_eq(DerivedState.get_card_counter(card_b, "+1/+1"), 2, "destination gains capped counters")
	assert_eq(
		DerivedState.get_card_counter(card_a, "+1/+1") + DerivedState.get_card_counter(card_b, "+1/+1"),
		3,
		"move_counter conserves total counters",
	)
	assert_eq(int(card_a.get("power", 0)), 3, "source derived power updates")
	assert_eq(int(card_b.get("power", 0)), 3, "destination derived power updates")
	assert_eq(int(card_a.get("toughness", 0)), 3, "source derived toughness updates")
	assert_eq(int(card_b.get("toughness", 0)), 3, "destination derived toughness updates")
	assert_eq(_events_of_type(events, "counter_moved").size(), 1, "one counter_moved event")
	assert_true(_events_of_type(events, "counter_added").is_empty(), "no counter_added event")
	assert_true(_events_of_type(events, "counter_removed").is_empty(), "no counter_removed event")
	var moved_payload: Dictionary = (
		(_events_of_type(events, "counter_moved")[0] as Dictionary).get("payload", {}) as Dictionary
	)
	assert_eq(int(moved_payload.get("amount", 0)), 2, "counter_moved amount is moved count")
	assert_eq(int(moved_payload.get("subject", -1)), unit_b, "counter_moved subject is destination")
	var moved_context: Dictionary = moved_payload.get("context", {})
	assert_eq(int(moved_context.get("from_instance_id", -1)), unit_a, "counter_moved from source")
	assert_eq(int(moved_context.get("to_instance_id", -1)), unit_b, "counter_moved to destination")
	# Reverse explicit direction (including task alias target_to_source) moves back, capped by availability.
	events.clear()
	var reverse := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{"op": "move_counter", "counter": "+1/+1", "amount": 5, "direction": "target_to_source"},
			{},
			events,
			{"source_instance_id": unit_a, "destination_instance_id": unit_b},
		)
	)
	assert_true(bool(reverse.get("ok", false)), "reverse move succeeds")
	assert_eq(int(reverse.get("moved", -1)), 2, "reverse moves available counters up to amount")
	assert_eq(DerivedState.get_card_counter(card_a, "+1/+1"), 3, "source regains counters")
	assert_eq(DerivedState.get_card_counter(card_b, "+1/+1"), 0, "destination empties counters")
	assert_eq(int(card_a.get("power", 0)), 5, "source derived power after reverse")
	assert_eq(int(card_b.get("power", 0)), 1, "destination derived power after reverse")
	assert_eq(_events_of_type(events, "counter_moved").size(), 1, "reverse emits counter_moved")
	# Direction either chooses the only legal direction (pull from destination to source).
	var unit_c := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_c", "industry", 1, 1), true, false
	)
	var unit_d := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_d", "industry", 1, 1), true, false
	)
	var card_c: Dictionary = engine.state.card_instances[str(unit_c)]
	var card_d: Dictionary = engine.state.card_instances[str(unit_d)]
	DerivedState.add_card_counter(engine, card_d, "+1/+1", 2, [], {"reason": "setup"})
	StatEffects.recompute(engine)
	events.clear()
	var pulled := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{"op": "move_counter", "counter": "+1/+1", "amount": 1, "up_to": true, "direction": "either"},
			{},
			events,
			{"source_instance_id": unit_c, "destination_instance_id": unit_d},
		)
	)
	assert_true(bool(pulled.get("ok", false)), "either direction pull succeeds")
	assert_eq(str(pulled.get("direction", "")), "destination_to_source", "either pulls from holder")
	assert_eq(DerivedState.get_card_counter(card_c, "+1/+1"), 1, "carrier pulls one counter")
	assert_eq(DerivedState.get_card_counter(card_d, "+1/+1"), 1, "holder retains one counter")
	assert_eq(int(card_c.get("power", 0)), 2, "pulled counter raises carrier power")
	assert_eq(int(card_d.get("power", 0)), 2, "holder derived power updates")
	# Both sides hold counters: declared source direction is deterministic priority.
	events.clear()
	var pushed := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{"op": "move_counter", "counter": "+1/+1", "amount": 1, "direction": "either"},
			{},
			events,
			{"source_instance_id": unit_c, "destination_instance_id": unit_d},
		)
	)
	assert_true(bool(pushed.get("ok", false)), "either direction push succeeds")
	assert_eq(str(pushed.get("direction", "")), "source_to_destination", "either prefers declared source")
	assert_eq(DerivedState.get_card_counter(card_c, "+1/+1"), 0, "source pushes its counter")
	assert_eq(DerivedState.get_card_counter(card_d, "+1/+1"), 2, "destination receives counter")
	# Zero counters on both units: no-op with no event.
	events.clear()
	var unit_e := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_e", "industry", 1, 1), true, false
	)
	var unit_f := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_f", "industry", 1, 1), true, false
	)
	var zero := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{"op": "move_counter", "counter": "+1/+1", "amount": 2, "up_to": true, "direction": "either"},
			{},
			events,
			{"source_instance_id": unit_e, "destination_instance_id": unit_f},
		)
	)
	assert_true(bool(zero.get("ok", false)), "zero-counter move is a no-op")
	assert_eq(int(zero.get("moved", -1)), 0, "zero counters moved")
	assert_true(_events_of_type(events, "counter_moved").is_empty(), "zero move emits no event")
	# Selector-based choice semantics: chosen destination is honored, declined choice skips.
	var unit_g := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_g", "industry", 1, 1), true, false
	)
	var unit_h := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_h", "industry", 1, 1), true, false
	)
	var unit_i := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counter_i", "industry", 1, 1), true, false
	)
	var card_g: Dictionary = engine.state.card_instances[str(unit_g)]
	var card_h: Dictionary = engine.state.card_instances[str(unit_h)]
	var card_i: Dictionary = engine.state.card_instances[str(unit_i)]
	DerivedState.add_card_counter(engine, card_h, "+1/+1", 1, [], {"reason": "setup"})
	DerivedState.add_card_counter(engine, card_i, "+1/+1", 1, [], {"reason": "setup"})
	StatEffects.recompute(engine)
	var selector_effect := {
		"op": "move_counter",
		"counter": "+1/+1",
		"amount": 1,
		"up_to": true,
		"direction": "either",
		"source": {"controller": "self", "zone": "battlefield", "kinds": ["unit"], "count": 1},
		"destination":
		{
			"controller": "friendly",
			"zone": "battlefield",
			"kinds": ["unit"],
			"filters": [{"id": "other"}],
			"optional": true,
		},
	}
	events.clear()
	var selected := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			selector_effect,
			{},
			events,
			{},
			{"source_instance_id": unit_g, "chosen_instance_ids": [unit_i], "chosen": [{"instance_id": unit_i}]},
		)
	)
	assert_true(bool(selected.get("ok", false)), "chosen selector move succeeds")
	assert_eq(DerivedState.get_card_counter(card_g, "+1/+1"), 1, "chosen destination pulls to source")
	assert_eq(DerivedState.get_card_counter(card_i, "+1/+1"), 0, "chosen destination loses counter")
	assert_eq(DerivedState.get_card_counter(card_h, "+1/+1"), 1, "unchosen unit is untouched")
	events.clear()
	var declined := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			selector_effect,
			{},
			events,
			{},
			{
				"source_instance_id": unit_g,
				"chosen_instance_ids": [],
				"chosen_declined": true,
			},
		)
	)
	assert_true(bool(declined.get("ok", false)), "declined destination selection skips cleanly")
	assert_eq(int(declined.get("moved", -1)), 0, "declined selection moves nothing")
	assert_eq(DerivedState.get_card_counter(card_h, "+1/+1"), 1, "declined selection leaves other units alone")
	assert_true(_events_of_type(events, "counter_moved").is_empty(), "declined selection emits no event")


func test_refit_literal_compiled_runtime_pull_push_auto_skip_and_choice_decline() -> void:
	var slice := Fixture._load_slice()
	var line_crew_runtime := Fixture._card_runtime(slice, "ind_u_line_crew")
	var host_def := Fixture._unit_runtime("probe_host", "industry", 1, 2)
	# 1. On entry with host counter, Refit pulls the host counter onto this unit.
	var engine = Fixture._new_engine(
		slice, {"p1_faction": "industry", "p1_deck": Fixture._runtime_deck(line_crew_runtime, 8)}
	)
	assert_true(Fixture._start_to_development(engine), "refit pull reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var host := Fixture._spawn_on_battlefield(engine, 0, host_def, true, false)
	var host_card: Dictionary = engine.state.card_instances[str(host)]
	DerivedState.add_card_counter(engine, host_card, "+1/+1", 1, [], {"reason": "setup"})
	StatEffects.recompute(engine)
	var log_start: int = int(engine.event_log.size())
	var crew_iid := Fixture._find_in_hand(engine, 0, "ind_u_line_crew")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", crew_iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "line crew deploys (pull)")
	assert_eq(str(DecisionManager.active(engine).get("kind", "")), "confirm", "Refit opens may confirm")
	Fixture._drain_pending(engine, {"choose_cards": [host]})
	var crew_card: Dictionary = engine.state.card_instances[str(crew_iid)]
	assert_eq(DerivedState.get_card_counter(host_card, "+1/+1"), 0, "host counter moved away")
	assert_eq(DerivedState.get_card_counter(crew_card, "+1/+1"), 1, "line crew gains host counter")
	assert_eq(int(crew_card.get("power", 0)), 3, "line crew derived power includes moved counter")
	assert_eq(int(crew_card.get("toughness", 0)), 3, "line crew derived toughness includes moved counter")
	assert_eq(int(host_card.get("power", 0)), 1, "host derived power reset after move")
	assert_eq(int(host_card.get("toughness", 0)), 2, "host derived toughness reset after move")
	assert_eq(_count_events_since(engine, log_start, "counter_moved"), 1, "Refit emits counter_moved")
	assert_eq(_count_events_since(engine, log_start, "counter_added"), 0, "Refit never emits counter_added")
	assert_eq(_count_events_since(engine, log_start, "counter_removed"), 0, "Refit never emits counter_removed")
	# 2. Declining the optional choose selection moves nothing.
	var engine2 = Fixture._new_engine(
		slice, {"p1_faction": "industry", "p1_deck": Fixture._runtime_deck(line_crew_runtime, 8)}
	)
	assert_true(Fixture._start_to_development(engine2), "refit decline reaches development")
	Fixture._give_resources(engine2, 0, "industry")
	var host2 := Fixture._spawn_on_battlefield(engine2, 0, host_def, true, false)
	var host2_card: Dictionary = engine2.state.card_instances[str(host2)]
	DerivedState.add_card_counter(engine2, host2_card, "+1/+1", 1, [], {"reason": "setup"})
	StatEffects.recompute(engine2)
	var crew2_iid := Fixture._find_in_hand(engine2, 0, "ind_u_line_crew")
	var deploy2 := Fixture._find_legal_card_action(engine2, "deploy_unit", crew2_iid)
	assert_true(bool(Fixture._submit_legal(engine2, deploy2).get("ok", false)), "line crew deploys (decline)")
	var confirm_decision := DecisionManager.active(engine2)
	assert_true(
		bool(_submit_answer(engine2, int(confirm_decision.get("decision_id", 0)), {"accepted": true}).get("ok", false)),
		"Refit may accepted",
	)
	var choose_decision := DecisionManager.active(engine2)
	assert_eq(str(choose_decision.get("kind", "")), "choose_cards", "Refit prompts choose one other unit")
	var decline_choice := _answer_with_response(engine2, {"instance_ids": []})
	assert_true(bool(decline_choice.get("ok", false)), "declining optional choose is valid")
	assert_true(engine2.state.pending_decisions.is_empty(), "declined Refit no longer pending")
	assert_eq(DerivedState.get_card_counter(host2_card, "+1/+1"), 1, "declined Refit leaves host counter")
	assert_eq(
		DerivedState.get_card_counter(engine2.state.card_instances[str(crew2_iid)], "+1/+1"),
		0,
		"declined Refit leaves carrier empty",
	)
	assert_eq(_count_events_since(engine2, 0, "ability_trigger_failed"), 0, "declined Refit clean")
	# 3. No counters / no other unit: Refit auto-skips without a prompt.
	var engine3 = Fixture._new_engine(
		slice, {"p1_faction": "industry", "p1_deck": Fixture._runtime_deck(line_crew_runtime, 8)}
	)
	assert_true(Fixture._start_to_development(engine3), "refit auto-skip reaches development")
	Fixture._give_resources(engine3, 0, "industry")
	Fixture._spawn_on_battlefield(engine3, 0, host_def, true, false)
	var crew3_iid := Fixture._find_in_hand(engine3, 0, "ind_u_line_crew")
	var deploy3 := Fixture._find_legal_card_action(engine3, "deploy_unit", crew3_iid)
	assert_true(bool(Fixture._submit_legal(engine3, deploy3).get("ok", false)), "line crew deploys (auto-skip)")
	assert_true(engine3.state.pending_decisions.is_empty(), "Refit auto-skips when no counters exist")
	assert_eq(_count_events_since(engine3, 0, "ability_trigger_failed"), 0, "auto-skipped Refit clean")
	# 4. Refit 2 compiled template honors both directions and the up_to N cap.
	var refit2_runtime := _literal_keyword_runtime(slice, "refit", {"n": 2}, "refit2_unit", 2, 2)
	var engine4 = Fixture._new_engine(slice, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine4), "refit2 push reaches development")
	var carrier := Fixture._spawn_on_battlefield(engine4, 0, refit2_runtime, true, false)
	var host4 := Fixture._spawn_on_battlefield(engine4, 0, host_def, true, false)
	var carrier_card: Dictionary = engine4.state.card_instances[str(carrier)]
	var host4_card: Dictionary = engine4.state.card_instances[str(host4)]
	DerivedState.add_card_counter(engine4, carrier_card, "+1/+1", 5, [], {"reason": "setup"})
	StatEffects.recompute(engine4)
	var push_start: int = int(engine4.event_log.size())
	var trigger_events: Array = []
	TriggerSystem.trigger_event(engine4, "unit_deployed", [0], {"subject": carrier}, trigger_events)
	assert_eq(str(DecisionManager.active(engine4).get("kind", "")), "confirm", "Refit 2 may confirm")
	Fixture._drain_pending(engine4, {"choose_cards": [host4]})
	assert_eq(DerivedState.get_card_counter(carrier_card, "+1/+1"), 3, "Refit 2 pushes up to N counters")
	assert_eq(DerivedState.get_card_counter(host4_card, "+1/+1"), 2, "host receives capped counters")
	assert_eq(int(carrier_card.get("power", 0)), 5, "carrier derived stats update after push")
	assert_eq(int(host4_card.get("power", 0)), 3, "host derived stats update after push")
	assert_eq(_count_events_since(engine4, push_start, "counter_moved"), 1, "Refit 2 push emits counter_moved")
	assert_eq(_count_events_since(engine4, push_start, "ability_trigger_failed"), 0, "Refit 2 push clean")
	var engine5 = Fixture._new_engine(slice, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine5), "refit2 pull reaches development")
	var carrier5 := Fixture._spawn_on_battlefield(engine5, 0, refit2_runtime, true, false)
	var host5 := Fixture._spawn_on_battlefield(engine5, 0, host_def, true, false)
	var carrier5_card: Dictionary = engine5.state.card_instances[str(carrier5)]
	var host5_card: Dictionary = engine5.state.card_instances[str(host5)]
	DerivedState.add_card_counter(engine5, host5_card, "+1/+1", 5, [], {"reason": "setup"})
	StatEffects.recompute(engine5)
	var pull_start: int = int(engine5.event_log.size())
	var trigger_events5: Array = []
	TriggerSystem.trigger_event(engine5, "unit_deployed", [0], {"subject": carrier5}, trigger_events5)
	assert_eq(str(DecisionManager.active(engine5).get("kind", "")), "confirm", "Refit 2 may confirm (pull)")
	Fixture._drain_pending(engine5, {"choose_cards": [host5]})
	assert_eq(DerivedState.get_card_counter(carrier5_card, "+1/+1"), 2, "Refit 2 pulls up to N counters")
	assert_eq(DerivedState.get_card_counter(host5_card, "+1/+1"), 3, "host loses capped counters")
	assert_eq(int(carrier5_card.get("power", 0)), 4, "carrier derived stats after pull")
	assert_eq(int(host5_card.get("power", 0)), 4, "host derived stats after pull")
	assert_eq(int(host5_card.get("toughness", 0)), 5, "host derived toughness after pull")
	assert_eq(_count_events_since(engine5, pull_start, "counter_moved"), 1, "Refit 2 pull emits counter_moved")
	assert_eq(_count_events_since(engine5, pull_start, "ability_trigger_failed"), 0, "Refit 2 pull clean")
