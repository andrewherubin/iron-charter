extends "res://tests/framework/test_case.gd"
## Reset alpha dev probe coverage:
## 1) curated engine scenarios for the 20 slice-derived entries (exact real
##    cost/decision/selector runtime paths, no workaround seeding), and
## 2) full ScenarioProbe coverage over all 105 compiled dev entries
##    (85 cards + 10 Leaders + 10 Doctrines) and all 142 compiled abilities.
## Component-cost optional triggers (Assemble Exert, Buyout sacrifice,
## Call in Favors Leverage), triggered passive Doctrine conditions, Refit
## direction/selection, and Warrant filter parameters execute through the real runtime.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const ProbeCache = preload("res://tests/framework/probe_cache.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")

const EXPECTED_IDS := [
	"com_d_compound_ledger",
	"com_i_collection_office",
	"com_l_sera_quill",
	"com_u_collection_agent",
	"gov_d_civic_ledger",
	"gov_l_magistrate_aldous",
	"gov_u_tax_assessor",
	"gov_x_enforcement_order",
	"ind_d_output_quota",
	"ind_i_assembly_jig",
	"ind_l_foreman_kessler",
	"ind_u_line_crew",
	"mil_d_field_discipline",
	"mil_l_marshal_vane",
	"mil_u_breach_column",
	"mil_x_conscription_drive",
	"und_d_street_network",
	"und_l_broker_vex",
	"und_u_grave_runner",
	"und_x_call_in_favors",
]


func _ability_names(definition: Dictionary) -> Array:
	var names: Array = []
	for raw in definition.get("abilities", []):
		if raw is Dictionary:
			names.append(str((raw as Dictionary).get("name", "")))
	names.sort()
	return names


func _find_ability(definition: Dictionary, name_part: String) -> Dictionary:
	for raw in definition.get("abilities", []):
		if raw is Dictionary and str((raw as Dictionary).get("name", "")).to_lower().contains(name_part):
			return raw
	return {}


func _effect_list_has_cost_type(effects: Array, cost_type: String) -> bool:
	for raw in effects:
		if not (raw is Dictionary):
			continue
		var effect: Dictionary = raw
		var raw_cost = effect.get("cost", null)
		if raw_cost is Array:
			for raw_component in raw_cost as Array:
				if raw_component is Dictionary and str((raw_component as Dictionary).get("type", "")) == cost_type:
					return true
		for key in ["then", "else", "body"]:
			if _effect_list_has_cost_type(effect.get(key, []), cost_type):
				return true
		if effect.get("modes", null) is Array:
			for raw_mode in effect.get("modes", []):
				if raw_mode is Dictionary:
					if _effect_list_has_cost_type((raw_mode as Dictionary).get("effects", []), cost_type):
						return true
	return false


func _probe_all(slice: Dictionary) -> Dictionary:
	var results: Dictionary = {}
	var blocked: Array = []
	for raw_id in EXPECTED_IDS:
		var entry_id := str(raw_id)
		if (slice["cards_by_id"] as Dictionary).has(entry_id):
			results[entry_id] = _probe_card(slice, slice["cards_by_id"][entry_id])
		elif (slice["leaders_by_id"] as Dictionary).has(entry_id):
			results[entry_id] = _probe_leader(slice, slice["leaders_by_id"][entry_id])
		elif (slice["doctrines_by_id"] as Dictionary).has(entry_id):
			results[entry_id] = _probe_doctrine(slice, slice["doctrines_by_id"][entry_id])
	for id in results.keys():
		for name in (results[id] as Dictionary).get("blocked", []):
			if not blocked.has(name):
				blocked.append(name)
	blocked.sort()
	return {"results": results, "blocked": blocked}


func _probe_card(slice: Dictionary, card: Dictionary) -> Dictionary:
	var card_id := str(card.get("id", ""))
	var result := {"id": card_id, "ok": false, "error": "UNPROBED_CARD", "exercised": [], "blocked": []}
	match card_id:
		"gov_u_tax_assessor":
			result = _probe_tax_assessor(slice, card)
		"mil_u_breach_column":
			result = _probe_breach_column(slice, card)
		"ind_u_line_crew":
			result = _probe_line_crew(slice, card)
		"com_u_collection_agent":
			result = _probe_collection_agent(slice, card)
		"und_u_grave_runner":
			result = _probe_grave_runner(slice, card)
		"gov_x_enforcement_order":
			result = _probe_enforcement_order(slice, card)
		"mil_x_conscription_drive":
			result = _probe_conscription_drive(slice, card)
		"ind_i_assembly_jig":
			result = _probe_assembly_jig(slice, card)
		"com_i_collection_office":
			result = _probe_collection_office(slice, card)
		"und_x_call_in_favors":
			result = _probe_call_in_favors(slice, card)
	return result


func _probe_leader(slice: Dictionary, leader: Dictionary) -> Dictionary:
	var leader_id := str(leader.get("id", ""))
	match leader_id:
		"gov_l_magistrate_aldous":
			return _probe_magistrate(slice, leader)
		"mil_l_marshal_vane":
			return _probe_marshal(slice, leader)
		"ind_l_foreman_kessler":
			return _probe_foreman(slice, leader)
		"com_l_sera_quill":
			return _probe_sera(slice, leader)
		"und_l_broker_vex":
			return _probe_broker(slice, leader)
	return {"id": leader_id, "ok": false, "error": "UNPROBED_LEADER", "exercised": [], "blocked": []}


func _probe_doctrine(slice: Dictionary, doctrine: Dictionary) -> Dictionary:
	var doctrine_id := str(doctrine.get("id", ""))
	match doctrine_id:
		"gov_d_civic_ledger":
			return _probe_civic(slice, doctrine)
		"mil_d_field_discipline":
			return _probe_field_discipline(slice, doctrine)
		"ind_d_output_quota":
			return _probe_output_quota(slice, doctrine)
		"com_d_compound_ledger":
			return _probe_compound(slice, doctrine)
		"und_d_street_network":
			return _probe_street_network(slice, doctrine)
	return {"id": doctrine_id, "ok": false, "error": "UNPROBED_DOCTRINE", "exercised": [], "blocked": []}


func _result(card_id: String, exercised: Array, blocked: Array = []) -> Dictionary:
	return {"id": card_id, "ok": true, "error": "", "exercised": exercised, "blocked": blocked}


func _count_events_since(engine, start_index: int, event_type: String) -> int:
	var count := 0
	for raw in engine.event_log.slice(start_index):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			count += 1
	return count


func _probe_add_counter(engine, target_iid: int) -> void:
	var events: Array = []
	EffectExecutor.apply_effects(
		engine,
		0,
		[{"op": "add_counter", "counter": "+1/+1", "amount": 1}],
		{},
		events,
		[{"instance_id": target_iid}],
		{}
	)
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	Fixture._drain_pending(engine)


func _probe_tax_assessor(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "gov_u_tax_assessor")
	var engine = Fixture._new_engine(slice, {"p1_faction": "government", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "tax assessor probe reaches development")
	Fixture._give_resources(engine, 0, "government")
	var iid := Fixture._find_in_hand(engine, 0, "gov_u_tax_assessor")
	assert_true(iid > 0, "tax assessor should be in hand")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", iid)
	assert_false(deploy.is_empty(), "tax assessor deploy should be legal")
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "tax assessor deploy succeeds")
	Fixture._drain_pending(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "Muster 1 creates one Citizen")
	Fixture._force_ready(engine, iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	assert_eq(engine.state.phase, GameState.Phase.COMBAT, "combat phase reached")
	var attack := Fixture._act(engine, 0, "declare_attackers", {"attackers": [{"instance_id": iid, "target_seat": 1}]})
	assert_true(bool(attack.get("ok", false)), "tax assessor attack succeeds")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "Assess 1 adds one Debt")
	return _result("gov_u_tax_assessor", ["Assess 1", "Muster 1"])


func _probe_breach_column(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "mil_u_breach_column")
	var engine = Fixture._new_engine(slice, {"p1_faction": "military", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "breach column probe reaches development")
	Fixture._give_resources(engine, 0, "military")
	var iid := Fixture._find_in_hand(engine, 0, "mil_u_breach_column")
	assert_true(iid > 0, "breach column should be in hand")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "breach column deploy succeeds")
	Fixture._drain_pending(engine)
	assert_eq(
		DerivedState.get_player_counter(engine.state.get_player(0), "command"),
		1,
		"Command 1 gains one Command",
	)
	Fixture._force_ready(engine, iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var blocker := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("probe_blocker", "military", 0, 2), true, false
	)
	var attack := Fixture._act(engine, 0, "declare_attackers", {"attackers": [{"instance_id": iid, "target_seat": 1}]})
	assert_true(bool(attack.get("ok", false)), "breach column attack succeeds")
	var block := (
		Fixture
		. _act(
			engine,
			1,
			"assign_blockers",
			{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": iid}]},
		)
	)
	assert_true(bool(block.get("ok", false)), "blocker assignment succeeds")
	Fixture._drain_pending(engine)
	var resolve := Fixture._act(engine, 0, "resolve_combat", {})
	assert_true(bool(resolve.get("ok", false)), "combat resolution succeeds")
	assert_eq(int(engine.state.get_player(1)["life"]), 23, "Breakthrough 1 deals one excess damage")
	assert_false(
		(engine.state.get_player(1)["zones"]["battlefield"] as Array).has(blocker),
		"blocker destroyed by lethal damage",
	)
	return _result("mil_u_breach_column", ["Breakthrough 1", "Command 1"])


func _probe_line_crew(slice: Dictionary, card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "ind_u_line_crew")
	var engine = Fixture._new_engine(slice, {"p1_faction": "industry", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "line crew probe reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var host := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_host", "industry", 1, 2), true, false
	)
	var host_card: Dictionary = engine.state.card_instances[str(host)]
	DerivedState.add_card_counter(engine, host_card, "+1/+1", 1, [], {"reason": "probe_setup"})
	StatEffects.recompute(engine)
	var refit_log_start: int = int(engine.event_log.size())
	var crew_iid := Fixture._find_in_hand(engine, 0, "ind_u_line_crew")
	assert_true(crew_iid > 0, "line crew should be in hand")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", crew_iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "line crew deploy succeeds")
	var crew_card: Dictionary = engine.state.card_instances[str(crew_iid)]
	assert_true(
		(
			not engine.state.pending_decisions.is_empty()
			and str((engine.state.pending_decisions[0] as Dictionary).get("kind", "")) == "confirm"
		),
		"Refit opens a confirm decision when a counter can move",
	)
	Fixture._drain_pending(engine, {"choose_cards": [host]})
	assert_eq(
		DerivedState.get_card_counter(host_card, "+1/+1"),
		0,
		"Refit pulls the chosen friendly unit's counter onto this unit",
	)
	assert_eq(DerivedState.get_card_counter(crew_card, "+1/+1"), 1, "Refit carrier gains the moved counter")
	assert_greater_equal(
		_count_events_since(engine, refit_log_start, "counter_moved"), 1, "move_counter emits counter_moved"
	)
	assert_eq(_count_events_since(engine, refit_log_start, "counter_added"), 0, "Refit never emits counter_added")
	assert_eq(_count_events_since(engine, refit_log_start, "counter_removed"), 0, "Refit never emits counter_removed")
	Fixture._force_ready(engine, crew_iid)
	var before_tokens := Fixture._count_battlefield_cards(engine, 0, "citizen_token")
	var assemble_log_start: int = int(engine.event_log.size())
	var trigger_events: Array = []
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, trigger_events)
	var decision_log := Fixture._drain_pending(engine)
	assert_true(decision_log.has("decision:pay_cost"), "Assemble offers a pay_cost Exert decision")
	assert_eq(
		_count_events_since(engine, assemble_log_start, "ability_trigger_failed"),
		0,
		"Assemble trigger resolves cleanly",
	)
	assert_greater_equal(
		_count_events_since(engine, assemble_log_start, "unit_committed"),
		1,
		"Assemble Exert emits unit_committed",
	)
	var after_tokens := Fixture._count_battlefield_cards(engine, 0, "citizen_token")
	assert_eq(after_tokens, before_tokens + 1, "Assemble 1 creates one Citizen token after paying Exert")
	assert_true(
		bool(crew_card.get("committed", false)),
		"Assemble exertion commits the unit",
	)
	var assemble_ability := _find_ability(card, "assemble")
	assert_true(_effect_list_has_cost_type(assemble_ability.get("effects", []), "commit"), "Assemble costs commit")
	return _result("ind_u_line_crew", ["Assemble 1", "Refit 1"], [])


func _probe_collection_agent(slice: Dictionary, card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "com_u_collection_agent")
	var engine = Fixture._new_engine(slice, {"p1_faction": "commerce", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "collection agent probe reaches development")
	Fixture._give_resources(engine, 0, "commerce")
	var victim := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_victim", "commerce", 1, 1), true, false
	)
	var buyout_log_start: int = int(engine.event_log.size())
	var agent_iid := Fixture._find_in_hand(engine, 0, "com_u_collection_agent")
	assert_true(agent_iid > 0, "collection agent should be in hand")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", agent_iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "collection agent deploys")
	assert_true(
		(
			not engine.state.pending_decisions.is_empty()
			and str((engine.state.pending_decisions[0] as Dictionary).get("kind", "")) == "pay_cost"
		),
		"Buyout opens a pay_cost sacrifice decision",
	)
	var decision_log := Fixture._drain_pending(engine)
	assert_true(decision_log.has("decision:pay_cost"), "Buyout pay_cost decision resolves")
	var agent_card: Dictionary = engine.state.card_instances[str(agent_iid)]
	assert_eq(DerivedState.get_card_counter(agent_card, "+1/+1"), 1, "Buyout adds one +1/+1 counter")
	assert_eq(str(engine.state.card_instances[str(victim)].get("zone", "")), "graveyard", "Buyout sacrificed victim")
	assert_greater_equal(
		_count_events_since(engine, buyout_log_start, "unit_sacrificed"), 1, "Buyout emits unit_sacrificed"
	)
	assert_eq(_count_events_since(engine, buyout_log_start, "unit_destroyed"), 0, "Buyout is not destruction")
	assert_eq(
		_count_events_since(engine, buyout_log_start, "ability_trigger_failed"),
		0,
		"Buyout trigger resolves cleanly",
	)
	var buyout_ability := _find_ability(card, "buyout")
	assert_true(_effect_list_has_cost_type(buyout_ability.get("effects", []), "sacrifice"), "Buyout costs sacrifice")
	Fixture._force_ready(engine, agent_iid)
	DebtHook.add_debt(engine, 0, 1, 1, [], {"cause": "probe"})
	var power_before := int(engine.state.card_instances[str(agent_iid)].get("power", 0))
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": agent_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "collection agent attack succeeds")
	Fixture._drain_pending(engine)
	assert_eq(
		int(engine.state.card_instances[str(agent_iid)].get("power", 0)),
		power_before + 1,
		"Collect 1 gives +1/+0 when defender has Debt",
	)
	return _result("com_u_collection_agent", ["Buyout 1", "Collect 1"], [])


func _probe_grave_runner(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "und_u_grave_runner")
	var engine = Fixture._new_engine(
		slice, {"p1_faction": "underworld", "p1_deck": Fixture._filler_deck("underworld", 8)}
	)
	assert_true(Fixture._start_to_development(engine), "grave runner probe reaches development")
	var runner := Fixture._spawn_on_battlefield(engine, 0, runtime, true, false)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": runner, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "grave runner attack succeeds")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "leverage"), 1, "Extort 1 gains Leverage")
	var engine2 = Fixture._new_engine(
		slice, {"p1_faction": "underworld", "p1_deck": Fixture._filler_deck("underworld", 8)}
	)
	assert_true(Fixture._start_to_development(engine2), "grave runner fallback probe reaches development")
	var runner2 := Fixture._spawn_on_battlefield(engine2, 0, runtime, true, false)
	var events: Array = []
	var damage := (
		EffectExecutor
		. apply_effect(
			engine2,
			0,
			{"op": "deal_damage", "amount": 5, "target": {"scope": "any_unit"}},
			{},
			events,
			{"instance_id": runner2},
		)
	)
	assert_true(bool(damage.get("ok", false)), "lethal damage applies to grave runner")
	Checkpoint.run(engine2, events)
	assert_false(
		(engine2.state.get_player(0)["zones"]["battlefield"] as Array).has(runner2),
		"grave runner is destroyed",
	)
	assert_greater_equal(
		Fixture._count_battlefield_cards(engine2, 0, "citizen_token"), 1, "Fallback 1 creates a Citizen"
	)
	return _result("und_u_grave_runner", ["Extort 1", "Fallback 1"])


func _probe_enforcement_order(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "gov_x_enforcement_order")
	var engine = Fixture._new_engine(slice, {"p1_faction": "government"})
	assert_true(Fixture._start_to_development(engine), "enforcement order probe reaches development")
	Fixture._give_resources(engine, 0, "government")
	var directive_iid := Fixture._give_card_to_hand(engine, 0, runtime)
	var enemy := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("probe_enemy", "military", 1, 2), true, false
	)
	var play := Fixture._find_legal_card_action(engine, "play_directive", directive_iid)
	assert_false(play.is_empty(), "enforcement order play should be legal")
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "enforcement order resolves")
	Fixture._drain_pending(engine)
	var enemy_card: Dictionary = engine.state.card_instances[str(enemy)]
	assert_true(DerivedState.has_status(enemy_card, DerivedState.STATUS_PINNED), "enforcement order pins target")
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "enforcement order creates a Citizen")
	return _result("gov_x_enforcement_order", ["Enforcement Order"])


func _probe_conscription_drive(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "mil_x_conscription_drive")
	var engine = Fixture._new_engine(slice, {"p1_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "conscription drive probe reaches development")
	Fixture._give_resources(engine, 0, "military")
	var directive_iid := Fixture._give_card_to_hand(engine, 0, runtime)
	var play := Fixture._find_legal_card_action(engine, "play_directive", directive_iid)
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "conscription drive resolves")
	Fixture._drain_pending(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "conscript_token"), 2, "two Conscript tokens are created")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "command"), 1, "gains 1 Command")
	for raw in engine.state.get_player(0)["zones"]["battlefield"]:
		var token: Dictionary = engine.state.card_instances[str(int(raw))]
		if str(token.get("card_id", "")) == "conscript_token":
			var caps := DerivedState.capabilities(token, 0)
			assert_true(bool(caps.get("cannot_block", false)), "Conscript cannot block")
			assert_true(bool(caps.get("must_attack", false)), "Conscript must attack")
	return _result("mil_x_conscription_drive", ["Press Gangs"])


func _probe_assembly_jig(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "ind_i_assembly_jig")
	var engine = Fixture._new_engine(slice, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine), "assembly jig probe reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var jig := Fixture._spawn_on_battlefield(engine, 0, runtime, true, false)
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = (p1["zones"]["hand"] as Array).size()
	var activate := Fixture._find_legal_ability(engine, jig)
	assert_false(activate.is_empty(), "assembly jig activation should be legal")
	assert_true(bool(Fixture._submit_legal(engine, activate).get("ok", false)), "assembly jig searches")
	Fixture._drain_pending(engine)
	assert_eq((p1["zones"]["hand"] as Array).size(), hand_before + 1, "search adds a Unit card to hand")
	assert_eq(int(p1["resources"]["industry"]["available"]), 19, "Pay 1 Industry paid")
	return _result("ind_i_assembly_jig", ["Run the Jig"])


func _probe_collection_office(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "com_i_collection_office")
	var engine = Fixture._new_engine(slice, {"p1_faction": "commerce"})
	assert_true(Fixture._start_to_development(engine), "collection office probe reaches development")
	Fixture._give_resources(engine, 0, "commerce")
	var office := Fixture._spawn_on_battlefield(engine, 0, runtime, true, false)
	var activate := Fixture._find_legal_ability(engine, office)
	assert_false(activate.is_empty(), "collection office activation should be legal")
	assert_true(bool(Fixture._submit_legal(engine, activate).get("ok", false)), "collection office applies Debt")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "target opponent gains 1 Debt")
	return _result("com_i_collection_office", ["Serve Notice"])


func _probe_call_in_favors(slice: Dictionary, _card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "und_x_call_in_favors")
	var engine = Fixture._new_engine(slice, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "call in favors probe reaches development")
	Fixture._give_resources(engine, 0, "underworld")
	var directive_iid := Fixture._give_card_to_hand(engine, 0, runtime)
	var play := Fixture._find_legal_card_action(engine, "play_directive", directive_iid)
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "call in favors resolves")
	Fixture._drain_pending(engine)
	assert_eq(int(engine.state.get_player(1)["life"]), 23, "without Leverage opponent loses 1 life")
	var engine2 = Fixture._new_engine(slice, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine2), "call in favors branch probe reaches development")
	Fixture._give_resources(engine2, 0, "underworld")
	var p1: Dictionary = engine2.state.get_player(0)
	DerivedState.add_player_counter(engine2, p1, "leverage", 2, [], {"seat": 0, "reason": "probe"})
	var directive2 := Fixture._give_card_to_hand(engine2, 0, runtime)
	var play2 := Fixture._find_legal_card_action(engine2, "play_directive", directive2)
	assert_true(bool(Fixture._submit_legal(engine2, play2).get("ok", false)), "call in favors leveraged resolves")
	Fixture._drain_pending(engine2)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "2 Leverage spent")
	assert_eq(int(engine2.state.get_player(1)["life"]), 21, "with Leverage opponent loses 3 total life")
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "Leverage sink leaves no residue")
	return _result("und_x_call_in_favors", ["Call in Favors"])


func _probe_magistrate(slice: Dictionary, _leader: Dictionary) -> Dictionary:
	var runtime := Fixture._leader_runtime(slice, "gov_l_magistrate_aldous")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "government", "p1_leader": runtime, "p1_deck": Fixture._filler_deck("government", 8)},
		)
	)
	assert_true(Fixture._start_to_development(engine), "magistrate probe reaches development")
	Fixture._give_resources(engine, 0, "government")
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_false(deploy.is_empty(), "leader deployment should be legal")
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "leader deploy succeeds")
	Fixture._drain_pending(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	Fixture._force_ready(engine, leader_iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": leader_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Magistrate attacks")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "Magistrate attack adds Debt")
	assert_true(bool(Fixture._act(engine, 1, "skip_blocks", {}).get("ok", false)), "P2 skips blocks")
	assert_true(bool(Fixture._act(engine, 0, "resolve_combat", {}).get("ok", false)), "combat resolves")
	Fixture._drain_pending(engine)
	var pay_events: Array = []
	DebtHook.pay_debt_card(engine, 1, 1, 1, pay_events, {"cause": "effect", "reason": "probe_debt_paid"})
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "another player paying Debt grants Magistrate 1 Ward")
	return _result("gov_l_magistrate_aldous", ["Draw the Ward", "Tax the Wary"])


func _probe_marshal(slice: Dictionary, _leader: Dictionary) -> Dictionary:
	var runtime := Fixture._leader_runtime(slice, "mil_l_marshal_vane")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "military", "p1_leader": runtime, "p1_deck": Fixture._filler_deck("military", 8)},
		)
	)
	assert_true(Fixture._start_to_development(engine), "marshal probe reaches development")
	Fixture._give_resources(engine, 0, "military")
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "Marshal deploys")
	Fixture._drain_pending(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_alpha", "military", 2, 2), true, false
	)
	Fixture._force_ready(engine, leader_iid)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(leader_iid)].get("power", 0)), 3, "no aura before attacking")
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 2, "ally base power before attacking")
	assert_true(Fixture._advance_to_combat(engine), "marshal probe reaches combat")
	var attack := (
		Fixture
		. _act(
			engine,
			0,
			"declare_attackers",
			{
				"attackers":
				[
					{"instance_id": leader_iid, "target_seat": 1},
					{"instance_id": ally, "target_seat": 1},
				]
			},
		)
	)
	assert_true(bool(attack.get("ok", false)), "Marshal and ally attack together")
	Fixture._drain_pending(engine)
	assert_eq(
		int(engine.state.card_instances[str(leader_iid)].get("power", 0)),
		4,
		"Field Logistics gives attacking Marshal +1/+0 with two attackers",
	)
	assert_eq(
		int(engine.state.card_instances[str(ally)].get("power", 0)),
		3,
		"Field Logistics gives attacking ally +1/+0 with two attackers",
	)
	var single_engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "military", "p1_leader": runtime, "p1_deck": Fixture._filler_deck("military", 8)},
		)
	)
	assert_true(Fixture._start_to_development(single_engine), "single-attacker probe reaches development")
	var single_vane := Fixture._spawn_on_battlefield(single_engine, 0, runtime, true, false)
	var solo := Fixture._spawn_on_battlefield(
		single_engine, 0, Fixture._unit_runtime("probe_solo", "military", 2, 2), true, false
	)
	assert_true(Fixture._advance_to_combat(single_engine), "single-attacker probe reaches combat")
	var solo_attack := Fixture._act(
		single_engine, 0, "declare_attackers", {"attackers": [{"instance_id": solo, "target_seat": 1}]}
	)
	assert_true(bool(solo_attack.get("ok", false)), "single unit attacks")
	Fixture._drain_pending(single_engine)
	assert_eq(
		int(single_engine.state.card_instances[str(solo)].get("power", 0)),
		2,
		"Field Logistics does not buff a lone attacker",
	)
	assert_eq(
		int(single_engine.state.card_instances[str(single_vane)].get("power", 0)),
		3,
		"Field Logistics does not buff a non-attacking Leader",
	)
	var block_engine = (
		Fixture
		. _new_engine(
			slice,
			{
				"p1_faction": "military",
				"p1_leader": runtime,
				"first_player_seat": 1,
				"p1_deck": Fixture._filler_deck("military", 8),
			},
		)
	)
	assert_true(Fixture._start_to_development(block_engine), "block probe reaches development")
	assert_true(Fixture._advance_to_combat(block_engine), "block probe reaches combat")
	var blocker := Fixture._spawn_on_battlefield(block_engine, 0, runtime, true, false)
	var attacker := Fixture._spawn_on_battlefield(
		block_engine, 1, Fixture._unit_runtime("probe_attacker", "military", 3, 3), true, false
	)
	var attack_block := Fixture._act(
		block_engine, 1, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 0}]}
	)
	assert_true(bool(attack_block.get("ok", false)), "P2 attacker declares")
	var block := (
		Fixture
		. _act(
			block_engine,
			0,
			"assign_blockers",
			{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": attacker}]},
		)
	)
	assert_true(bool(block.get("ok", false)), "Marshal blocks")
	Fixture._drain_pending(block_engine)
	assert_eq(
		int(block_engine.state.card_instances[str(attacker)].get("power", 0)),
		2,
		"Hold the Line gives the blocked attacker -1 power",
	)
	return _result("mil_l_marshal_vane", ["Field Logistics", "Hold the Line"])


func _probe_foreman(slice: Dictionary, _leader: Dictionary) -> Dictionary:
	var runtime := Fixture._leader_runtime(slice, "ind_l_foreman_kessler")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "industry", "p1_leader": runtime, "p1_deck": Fixture._filler_deck("industry", 8)},
		)
	)
	assert_true(Fixture._start_to_development(engine), "foreman probe reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "Foreman deploys")
	Fixture._drain_pending(engine)
	var dummy := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_worker", "industry", 1, 1), true, false
	)
	var invested := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_invested", "industry", 1, 1), true, false
	)
	var other := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_other", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(
		int(engine.state.card_instances[str(dummy)].get("toughness", 0)),
		1,
		"static aura ignores friendly units without a +1/+1 counter",
	)
	_probe_add_counter(engine, invested)
	var invested_card: Dictionary = engine.state.card_instances[str(invested)]
	assert_eq(DerivedState.get_card_counter(invested_card, "+1/+1"), 1, "+1/+1 counter added")
	assert_eq(int(invested_card.get("power", 0)), 3, "counter + trigger gives +2/+0 over base")
	assert_eq(int(invested_card.get("toughness", 0)), 3, "counter + static aura gives +1/+1 over base")
	_probe_add_counter(engine, other)
	var other_card: Dictionary = engine.state.card_instances[str(other)]
	assert_eq(int(other_card.get("power", 0)), 2, "second counter placement same turn does not get +1/+0")
	assert_eq(int(other_card.get("toughness", 0)), 3, "counter + static aura on second unit")
	return _result("ind_l_foreman_kessler", ["Invest in the Line", "Line Discipline"])


func _probe_sera(slice: Dictionary, _leader: Dictionary) -> Dictionary:
	var runtime := Fixture._leader_runtime(slice, "com_l_sera_quill")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "commerce", "p1_leader": runtime, "p1_deck": Fixture._filler_deck("commerce", 8)},
		)
	)
	assert_true(Fixture._start_to_development(engine), "Sera Quill probe reaches development")
	Fixture._give_resources(engine, 0, "commerce")
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "Sera Quill deploys")
	Fixture._drain_pending(engine)
	var leader_iid := int(engine.state.get_player(0)["leader"]["instance_id"])
	Fixture._force_ready(engine, leader_iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": leader_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Sera Quill attacks")
	Fixture._drain_pending(engine)
	var p2: Dictionary = engine.state.get_player(1)
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 1, "attack adds one Debt")
	assert_true(bool(Fixture._act(engine, 1, "skip_blocks", {}).get("ok", false)), "P2 skips blocks")
	assert_true(bool(Fixture._act(engine, 0, "resolve_combat", {}).get("ok", false)), "combat resolves")
	Fixture._drain_pending(engine)
	var life_before := int(p2["life"])
	var pay_events: Array = []
	DebtHook.pay_debt_card(engine, 1, 1, 1, pay_events, {"cause": "effect", "reason": "probe_debt_paid"})
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	Fixture._drain_pending(engine)
	assert_eq(int(p2["life"]), life_before - 1, "another player paying Debt makes that player lose 1 life")
	return _result("com_l_sera_quill", ["Call the Note", "Leverage the Debt"])


func _probe_broker(slice: Dictionary, _leader: Dictionary) -> Dictionary:
	var runtime := Fixture._leader_runtime(slice, "und_l_broker_vex")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "underworld", "p1_leader": runtime, "p1_deck": Fixture._filler_deck("underworld", 8)},
		)
	)
	assert_true(Fixture._start_to_development(engine), "Broker Vex probe reaches development")
	Fixture._give_resources(engine, 0, "underworld")
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "Broker Vex deploys")
	Fixture._drain_pending(engine)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Broker Vex needs 2 Leverage")
	Fixture._force_ready(engine, leader_iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": leader_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Broker Vex attacks")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 1, "attack gains Leverage")
	assert_true(bool(Fixture._act(engine, 1, "skip_blocks", {}).get("ok", false)), "P2 skips blocks")
	assert_true(bool(Fixture._act(engine, 0, "resolve_combat", {}).get("ok", false)), "combat resolves")
	Fixture._drain_pending(engine)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to post-combat development")
	DerivedState.add_player_counter(engine, p1, "leverage", 1, [], {"seat": 0, "reason": "probe"})
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 2, "Broker Vex has 2 Leverage")
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Broker Vex activated ability should be legal with 2 Leverage")
	var life_before := int(p2["life"])
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Broker Vex spend 2 Leverage resolves")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "2 Leverage spent")
	assert_eq(int(p2["life"]), life_before - 2, "activated ability deals 2 life loss")
	return _result("und_l_broker_vex", ["Call in Debts", "Quiet Pressure"])


func _pass_to_combat(engine, combat_seat: int) -> bool:
	for _i in range(24):
		if int(engine.state.active_seat) == combat_seat and int(engine.state.phase) == GameState.Phase.COMBAT:
			return true
		var active := int(engine.state.active_seat)
		if not bool(Fixture._act(engine, active, "end_phase").get("ok", false)):
			return false
	return false


func _resolve_doctrine_triggers(engine) -> void:
	var events: Array = []
	engine._resolve_pending_triggers(events)
	Fixture._drain_pending(engine)


func _probe_civic(slice: Dictionary, _doctrine: Dictionary) -> Dictionary:
	var runtime := Fixture._doctrine_runtime(slice, "gov_d_civic_ledger")
	var engine = Fixture._new_engine(
		slice, {"p1_faction": "government", "p1_doctrine": runtime, "p1_doctrine_id": "gov_d_civic_ledger"}
	)
	assert_true(Fixture._start_to_development(engine), "civic ledger probe reaches development")
	assert_true(Fixture._find_legal_doctrine(engine).is_empty(), "passive Civic Ledger offers no activation")
	var attacker := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("probe_attacker", "military", 1, 1), true, false
	)
	assert_true(_pass_to_combat(engine, 1), "civic ledger probe reaches P2 combat")
	var attack := Fixture._act(
		engine, 1, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 0}]}
	)
	assert_true(bool(attack.get("ok", false)), "P2 attacks P1")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "ward"), 1, "first attack gains Ward")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "attacker gains Debt")
	return _result("gov_d_civic_ledger", ["Civic Defense"])


func _probe_field_discipline(slice: Dictionary, _doctrine: Dictionary) -> Dictionary:
	var runtime := Fixture._doctrine_runtime(slice, "mil_d_field_discipline")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{
				"p1_faction": "military",
				"p1_doctrine": runtime,
				"p1_doctrine_id": "mil_d_field_discipline",
			},
		)
	)
	assert_true(Fixture._start_to_development(engine), "field discipline probe reaches development")
	var blocker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_blocker", "military", 1, 2), true, false
	)
	var attacker := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("probe_attacker", "government", 2, 2), true, false
	)
	assert_true(_pass_to_combat(engine, 1), "field discipline probe reaches P2 combat")
	var attack := Fixture._act(
		engine, 1, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 0}]}
	)
	assert_true(bool(attack.get("ok", false)), "P2 attacks P1")
	var block := (
		Fixture
		. _act(
			engine,
			0,
			"assign_blockers",
			{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": attacker}]},
		)
	)
	assert_true(bool(block.get("ok", false)), "P1 blocks with Field Discipline unit")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "command"), 1, "first block gains 1 Command")
	var blocker_card: Dictionary = engine.state.card_instances[str(blocker)]
	assert_eq(int(blocker_card.get("power", 0)), 2, "blocker gets +1 power")
	assert_eq(int(blocker_card.get("toughness", 0)), 2, "blocker gets +0 toughness (field discipline +1/+0)")
	return _result("mil_d_field_discipline", ["Hold the Line"])


func _probe_output_quota(slice: Dictionary, _doctrine: Dictionary) -> Dictionary:
	var runtime := Fixture._doctrine_runtime(slice, "ind_d_output_quota")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "industry", "p1_doctrine": runtime, "p1_doctrine_id": "ind_d_output_quota"},
		)
	)
	assert_true(Fixture._start_to_development(engine), "output quota probe reaches development")
	var events: Array = []
	EffectExecutor.apply_effects(
		engine,
		0,
		[{"op": "create_token", "token": "citizen_token", "count": 1, "controller": "controller"}],
		{},
		events,
		[],
		{}
	)
	_resolve_doctrine_triggers(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 2, "token creation adds one Citizen")
	return _result("ind_d_output_quota", ["Quota Bonus"])


func _probe_compound(slice: Dictionary, _doctrine: Dictionary) -> Dictionary:
	var runtime := Fixture._doctrine_runtime(slice, "com_d_compound_ledger")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "commerce", "p1_doctrine": runtime, "p1_doctrine_id": "com_d_compound_ledger"},
		)
	)
	assert_true(Fixture._start_to_development(engine), "compound ledger probe reaches development")
	var attacker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_attacker", "commerce", 2, 2), true, false
	)
	DerivedState.set_player_counter(engine.state.get_player(1), "debt", 2)
	assert_true(_pass_to_combat(engine, 0), "compound ledger probe reaches combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "friendly unit attacks indebted player")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 2, "defender at Debt cap 2")
	assert_eq(int(engine.state.get_player(1)["life"]), 23, "defender loses 1 life")
	return _result("com_d_compound_ledger", ["Compound the Interest"])


func _probe_street_network(slice: Dictionary, _doctrine: Dictionary) -> Dictionary:
	var runtime := Fixture._doctrine_runtime(slice, "und_d_street_network")
	var engine = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "underworld", "p1_doctrine": runtime, "p1_doctrine_id": "und_d_street_network"},
		)
	)
	assert_true(Fixture._start_to_development(engine), "street network probe reaches development")
	var p1: Dictionary = engine.state.get_player(0)
	var events: Array = []
	DerivedState.add_player_counter(engine, p1, "leverage", 1, events, {"seat": 0, "reason": "probe"})
	_resolve_doctrine_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 2, "first Leverage gain adds 1")
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_crew", "underworld", 1, 1), true, false
	)
	var destroy_events: Array = []
	Checkpoint.destroy_nonleader(engine, p1, unit, destroy_events, "probe")
	_resolve_doctrine_triggers(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "non-token destruction creates Citizen")
	return _result("und_d_street_network", ["Street Favor", "Street Remembers"])


func test_slice_derived_entries_curated_probe_covers_every_ability() -> void:
	var slice := Fixture._load_dev()
	var probe := _probe_all(slice)
	var results: Dictionary = probe["results"]
	var ids: Array = results.keys()
	ids.sort()
	var expected := EXPECTED_IDS.duplicate()
	expected.sort()
	assert_eq(ids, expected, "all 20 curated slice-derived entries are probed")
	var blocked: Array = probe["blocked"]
	assert_true(blocked.is_empty(), "curated runtime probe has no blocked abilities: %s" % str(blocked))
	var total_abilities := 0
	var exercised_total := 0
	for raw_def in slice["cards"] + slice["leaders"] + slice["doctrines"]:
		var definition: Dictionary = raw_def
		var definition_id := str(definition["id"])
		if not expected.has(definition_id):
			continue
		var probe_result: Dictionary = results.get(definition_id, {})
		assert_true(bool(probe_result.get("ok", false)), "%s probe succeeds" % definition_id)
		var expected_names := _ability_names(definition)
		var exercised: Array = (probe_result.get("exercised", []) as Array).duplicate()
		exercised.sort()
		assert_eq(
			exercised,
			expected_names,
			"%s exercises every compiled ability (including keyword expansions)" % definition_id,
		)
		total_abilities += expected_names.size()
		exercised_total += exercised.size()
	assert_eq(exercised_total, total_abilities, "curated probe coverage is 100% of slice-derived abilities")
	assert_greater(total_abilities, 0, "curated slice-derived entries compile abilities")


func test_alpha_dev_scenario_probe_covers_all_105_entries_and_142_abilities() -> void:
	var result: Dictionary = ProbeCache.run_all_default()
	assert_true(result.get("ok", false), "scenario probe should pass: %s" % str(result.get("errors", [])))
	var dev_cards: Dictionary = result.get("dev_cards", {})
	var dev_leaders: Dictionary = result.get("dev_leaders", {})
	var dev_doctrines: Dictionary = result.get("dev_doctrines", {})
	var dev_abilities: Dictionary = result.get("dev_abilities", {})
	assert_eq(dev_cards.size(), 85, "all 85 alpha dev cards probed")
	assert_eq(dev_leaders.size(), 10, "all 10 alpha dev Leaders probed")
	assert_eq(dev_doctrines.size(), 10, "all 10 alpha dev Doctrines probed")
	for card_id in dev_cards.keys():
		assert_true(
			bool((dev_cards[card_id] as Dictionary).get("ok", false)), "dev card %s probe succeeds" % str(card_id)
		)
	for leader_id in dev_leaders.keys():
		assert_true(
			bool((dev_leaders[leader_id] as Dictionary).get("ok", false)),
			"dev leader %s probe succeeds" % str(leader_id)
		)
	for doctrine_id in dev_doctrines.keys():
		assert_true(
			bool((dev_doctrines[doctrine_id] as Dictionary).get("ok", false)),
			"dev doctrine %s probe succeeds" % str(doctrine_id),
		)
	var measured := 0
	for ability_id in dev_abilities.keys():
		if bool((dev_abilities[ability_id] as Dictionary).get("measured", false)):
			measured += 1
	assert_eq(dev_abilities.size(), 142, "142 compiled dev abilities including keyword expansions")
	assert_eq(measured, 142, "all 142 compiled dev abilities are measured")
	var coverage: Dictionary = (result.get("mechanics", {}) as Dictionary).get("launch_coverage", {})
	assert_true(bool(coverage.get("all_covered", false)), "launch coverage manifest complete")
	assert_eq((coverage.get("missing", []) as Array).size(), 0, "no launch coverage gaps")
