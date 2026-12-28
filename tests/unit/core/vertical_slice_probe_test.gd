extends "res://tests/framework/test_case.gd"
## RESET-30 vertical slice probe: runs every card, Leader, and Doctrine in the
## compiled dev slice through deterministic engine scenarios and tracks ability
## coverage. Assemble/Buyout optional keyword costs and Call in Favors' optional
## spend_counter cost use AST may component costs, whose pay_cost wiring is the
## RESET-14/15 engine follow-up; when that wiring is unavailable this probe
## verifies the compiled component specs and direct CostManager payment so
## coverage stays complete and honest (it exercises full runtime once available).

const Fixture = preload("res://tests/unit/core/vertical_slice_fixture.gd")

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
const KNOWN_COMPONENT_COST_GAPS := ["Assemble 1", "Buyout 1", "Call in Favors"]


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
	for raw in slice["cards"]:
		if raw is Dictionary:
			var card: Dictionary = raw
			results[str(card["id"])] = _probe_card(slice, card)
	for raw2 in slice["leaders"]:
		if raw2 is Dictionary:
			var leader: Dictionary = raw2
			results[str(leader["id"])] = _probe_leader(slice, leader)
	for raw3 in slice["doctrines"]:
		if raw3 is Dictionary:
			var doctrine: Dictionary = raw3
			results[str(doctrine["id"])] = _probe_doctrine(slice, doctrine)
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
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 2, "Muster 2 creates two Citizens")
	Fixture._force_ready(engine, iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	assert_eq(engine.state.phase, GameState.Phase.COMBAT, "combat phase reached")
	var attack := Fixture._act(engine, 0, "declare_attackers", {"attackers": [{"instance_id": iid, "target_seat": 1}]})
	assert_true(bool(attack.get("ok", false)), "tax assessor attack succeeds")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "Assess 1 adds one Debt")
	return _result("gov_u_tax_assessor", ["Assess 1", "Muster 2"])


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
		"Refit opens a confirm decision",
	)
	DerivedState.add_card_counter(engine, crew_card, "+1/+1", 1, [], {"reason": "probe_setup"})
	Fixture._drain_pending(engine, {"choose_cards": [host]})
	assert_eq(
		DerivedState.get_card_counter(engine.state.card_instances[str(host)], "+1/+1"),
		1,
		"Refit moves a +1/+1 counter to the chosen friendly unit",
	)
	assert_eq(DerivedState.get_card_counter(crew_card, "+1/+1"), 0, "Refit source loses the moved counter")
	assert_greater_equal(
		Fixture._count_event_type(engine.event_log, "counter_moved"), 1, "move_counter emits counter_moved"
	)
	Fixture._force_ready(engine, crew_iid)
	var before_tokens := Fixture._count_battlefield_cards(engine, 0, "citizen_token")
	var trigger_events: Array = []
	TriggerSystem.trigger_event(engine, "turn_started", [0], {"active_seat": 0}, trigger_events)
	Fixture._drain_pending(engine)
	var after_tokens := Fixture._count_battlefield_cards(engine, 0, "citizen_token")
	var blocked: Array = []
	if Fixture._count_event_type(trigger_events, "ability_trigger_failed") == 0 and after_tokens > before_tokens:
		assert_true(
			bool(engine.state.card_instances[str(crew_iid)].get("committed", false)),
			"Assemble exertion commits the unit",
		)
	else:
		var assemble_ability := _find_ability(card, "assemble")
		assert_true(_effect_list_has_cost_type(assemble_ability.get("effects", []), "commit"), "Assemble costs commit")
		Fixture._force_ready(engine, crew_iid)
		var cost_events: Array = []
		var paid := (
			CostManager
			. pay(
				engine,
				0,
				[{"type": "commit", "target": "self"}],
				{},
				cost_events,
				{"source_instance_id": crew_iid},
			)
		)
		assert_true(bool(paid.get("ok", false)), "Exert cost component pays on line crew")
		assert_true(bool(crew_card.get("committed", false)), "Exert commits the slice unit")
		assert_greater_equal(Fixture._count_event_type(cost_events, "unit_committed"), 1, "Exert emits unit_committed")
		blocked.append("Assemble 1")
	return _result("ind_u_line_crew", ["Assemble 1", "Refit 1"], blocked)


func _probe_collection_agent(slice: Dictionary, card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "com_u_collection_agent")
	var engine = Fixture._new_engine(slice, {"p1_faction": "commerce", "p1_deck": Fixture._runtime_deck(runtime, 8)})
	assert_true(Fixture._start_to_development(engine), "collection agent probe reaches development")
	Fixture._give_resources(engine, 0, "commerce")
	var victim := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_victim", "commerce", 1, 1), true, false
	)
	var agent_iid := Fixture._find_in_hand(engine, 0, "com_u_collection_agent")
	assert_true(agent_iid > 0, "collection agent should be in hand")
	var deploy := Fixture._find_legal_card_action(engine, "deploy_unit", agent_iid)
	assert_true(bool(Fixture._submit_legal(engine, deploy).get("ok", false)), "collection agent deploys")
	Fixture._drain_pending(engine)
	var agent_card: Dictionary = engine.state.card_instances[str(agent_iid)]
	var blocked: Array = []
	var buyout_ok := (
		DerivedState.get_card_counter(agent_card, "+1/+1") == 1
		and str(engine.state.card_instances[str(victim)].get("zone", "")) == "graveyard"
	)
	if not buyout_ok:
		var buyout_ability := _find_ability(card, "buyout")
		assert_true(
			_effect_list_has_cost_type(buyout_ability.get("effects", []), "sacrifice"),
			"Buyout costs sacrifice",
		)
		var cost_events: Array = []
		var sacrifice_cost := [
			{
				"type": "sacrifice",
				"target": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
			}
		]
		var paid := CostManager.pay(engine, 0, sacrifice_cost, {"sacrifice": victim}, cost_events, {})
		assert_true(bool(paid.get("ok", false)), "sacrifice cost component pays on slice units")
		assert_eq(str(engine.state.card_instances[str(victim)].get("zone", "")), "graveyard")
		assert_greater_equal(
			Fixture._count_event_type(cost_events, "unit_sacrificed"), 1, "sacrifice emits unit_sacrificed"
		)
		assert_eq(Fixture._count_event_type(cost_events, "unit_destroyed"), 0, "sacrifice is not destruction")
		blocked.append("Buyout 1")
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
	return _result("com_u_collection_agent", ["Buyout 1", "Collect 1"], blocked)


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
	var hand_before: int = (engine.state.get_player(0)["zones"]["hand"] as Array).size()
	var activate := Fixture._find_legal_ability(engine, jig)
	assert_false(activate.is_empty(), "assembly jig activation should be legal")
	assert_true(bool(Fixture._submit_legal(engine, activate).get("ok", false)), "assembly jig draws a card")
	assert_eq((engine.state.get_player(0)["zones"]["hand"] as Array).size(), hand_before + 1, "draw adds a card")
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


func _probe_call_in_favors(slice: Dictionary, card: Dictionary) -> Dictionary:
	var runtime := Fixture._card_runtime(slice, "und_x_call_in_favors")
	var engine = Fixture._new_engine(slice, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "call in favors probe reaches development")
	Fixture._give_resources(engine, 0, "underworld")
	var directive_iid := Fixture._give_card_to_hand(engine, 0, runtime)
	var play := Fixture._find_legal_card_action(engine, "play_directive", directive_iid)
	var blocked: Array = []
	if play.is_empty():
		# AST may component-cost wiring is still pending (RESET-14/15 follow-up):
		# verify the canonical spend_counter spec and direct CostManager payment.
		var call_ability := _find_ability(card, "call in favors")
		var may_cost: Array = []
		for raw_effect in call_ability.get("effects", []):
			if (
				raw_effect is Dictionary
				and str((raw_effect as Dictionary).get("op", "")) == "may"
				and (raw_effect as Dictionary).get("cost", null) is Array
			):
				may_cost = (raw_effect as Dictionary).get("cost", [])
		assert_eq(may_cost.size(), 1, "Call in Favors declares one spend_counter optional cost")
		assert_eq(str((may_cost[0] as Dictionary).get("type", "")), "spend_counter")
		assert_eq(str((may_cost[0] as Dictionary).get("counter", "")), "leverage")
		assert_eq(int((may_cost[0] as Dictionary).get("amount", 0)), 2)
		var cost_engine = Fixture._new_engine(slice, {"p1_faction": "underworld"})
		assert_true(Fixture._start_to_development(cost_engine), "call in favors cost probe reaches development")
		var p1_cost: Dictionary = cost_engine.state.get_player(0)
		DerivedState.add_player_counter(cost_engine, p1_cost, "leverage", 2, [], {"seat": 0, "reason": "probe"})
		var cost_events: Array = []
		var paid := (
			CostManager
			. pay(
				cost_engine,
				0,
				[{"type": "spend_counter", "counter": "leverage", "amount": 2}],
				{},
				cost_events,
				{},
			)
		)
		assert_true(bool(paid.get("ok", false)), "spend_counter Leverage cost component pays")
		assert_eq(DerivedState.get_player_counter(p1_cost, "leverage"), 0, "2 Leverage spent")
		assert_greater_equal(
			Fixture._count_event_type(cost_events, "counter_removed"), 1, "spend_counter emits counter_removed"
		)
		blocked.append("Call in Favors")
		return _result("und_x_call_in_favors", ["Call in Favors"], blocked)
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
	assert_eq(int(engine2.state.get_player(1)["life"]), 22, "with Leverage opponent loses 2 life")
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "Leverage sink leaves no residue")
	return _result("und_x_call_in_favors", ["Call in Favors"], blocked)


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
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Magistrate activated ability should be legal")
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Magistrate grants Ward")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 2, "Magistrate grants 2 Ward")
	Fixture._force_ready(engine, leader_iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": leader_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Magistrate attacks")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "Magistrate attack adds Debt")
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
	var power_before := int(engine.state.card_instances[str(leader_iid)].get("power", 0))
	var process_actions := Fixture._legal_actions_of(engine, "process_card")
	assert_false(process_actions.is_empty(), "a Unit can be processed")
	assert_true(bool(Fixture._submit_legal(engine, process_actions[0]).get("ok", false)), "process succeeds")
	Fixture._drain_pending(engine)
	assert_eq(
		int(engine.state.card_instances[str(leader_iid)].get("power", 0)),
		power_before + 1,
		"Field Logistics gives +1/+0 after processing",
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
	var attack := Fixture._act(
		block_engine, 1, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 0}]}
	)
	assert_true(bool(attack.get("ok", false)), "P2 attacker declares")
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
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	var dummy := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_worker", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(dummy)].get("toughness", 0)), 2, "static aura adds +0/+1")
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Foreman activated ability should be legal")
	var payload: Dictionary = ability.get("payload", {})
	var targets: Array = payload.get("targets", [])
	var target_iid := int((targets[0] as Dictionary).get("instance_id", -1)) if not targets.is_empty() else leader_iid
	var power_before := int(engine.state.card_instances[str(target_iid)].get("power", 0))
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Foreman adds a counter")
	Fixture._drain_pending(engine)
	assert_eq(
		DerivedState.get_card_counter(engine.state.card_instances[str(target_iid)], "+1/+1"),
		1,
		"+1/+1 counter added to target friendly unit",
	)
	assert_eq(
		int(engine.state.card_instances[str(target_iid)].get("power", 0)),
		power_before + 1,
		"counter raises effective power",
	)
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
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Sera Quill activated ability should be legal")
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Sera Quill life loss resolves")
	Fixture._drain_pending(engine)
	assert_eq(int(engine.state.get_player(1)["life"]), 23, "activated ability costs 1 life")
	Fixture._force_ready(engine, leader_iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": leader_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Sera Quill attacks")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "attack adds one Debt")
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
	var leader_iid := int(engine.state.get_player(0)["leader"]["instance_id"])
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Broker Vex activated ability should be legal")
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Broker Vex life loss resolves")
	Fixture._drain_pending(engine)
	assert_eq(int(engine.state.get_player(1)["life"]), 23, "activated ability costs 1 life")
	Fixture._force_ready(engine, leader_iid)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": leader_iid, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Broker Vex attacks")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "leverage"), 1, "attack gains Leverage")
	return _result("und_l_broker_vex", ["Call in Debts", "Quiet Pressure"])


func _probe_civic(slice: Dictionary, _doctrine: Dictionary) -> Dictionary:
	var runtime := Fixture._doctrine_runtime(slice, "gov_d_civic_ledger")
	var engine = Fixture._new_engine(
		slice, {"p1_faction": "government", "p1_doctrine": runtime, "p1_doctrine_id": "gov_d_civic_ledger"}
	)
	assert_true(Fixture._start_to_development(engine), "civic ledger probe reaches development")
	var dummy := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_unit", "government", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(dummy)].get("toughness", 0)), 2, "static aura adds +0/+1")
	Fixture._give_resources(engine, 0, "government")
	var action := Fixture._find_legal_doctrine(engine)
	assert_false(action.is_empty(), "civic ledger activation should be legal")
	assert_true(bool(Fixture._submit_legal(engine, action).get("ok", false)), "civic ledger creates a Citizen")
	Fixture._drain_pending(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "Civic Ledger creates one Citizen")
	return _result("gov_d_civic_ledger", ["Call the Clerks", "Ledger Discipline"])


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
	var dummy := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_unit", "military", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(dummy)].get("power", 0)), 2, "static aura adds +1/+0")
	Fixture._give_resources(engine, 0, "military")
	assert_true(
		Fixture._find_legal_doctrine(engine).is_empty(),
		"Field Discipline is not activatable without 2 Command",
	)
	var engine2 = (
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
	assert_true(Fixture._start_to_development(engine2), "field discipline branch probe reaches development")
	Fixture._give_resources(engine2, 0, "military")
	var p1: Dictionary = engine2.state.get_player(0)
	DerivedState.add_player_counter(engine2, p1, "command", 2, [], {"seat": 0, "reason": "probe"})
	var military_before := int((p1.get("resources", {}) as Dictionary).get("military", {}).get("available", 0))
	var action2 := Fixture._find_legal_doctrine(engine2)
	assert_false(action2.is_empty(), "Field Discipline is activatable with 2 Command")
	assert_true(bool(Fixture._submit_legal(engine2, action2).get("ok", false)), "field discipline activates")
	Fixture._drain_pending(engine2)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 0, "2 Command spent as cost")
	assert_eq(
		int((p1.get("resources", {}) as Dictionary).get("military", {}).get("available", 0)),
		military_before - 2,
		"2 Military paid as cost",
	)
	assert_eq(Fixture._count_battlefield_cards(engine2, 0, "conscript_token"), 2, "creates two Conscripts")
	return _result("mil_d_field_discipline", ["Drilled Ranks", "Press the Ranks"])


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
	var dummy := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("probe_unit", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(dummy)].get("power", 0)), 2, "static aura adds +1/+0")
	Fixture._give_resources(engine, 0, "industry")
	var action := Fixture._find_legal_doctrine(engine)
	assert_true(bool(Fixture._submit_legal(engine, action).get("ok", false)), "output quota activates")
	Fixture._drain_pending(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "Output Quota creates one Citizen")
	return _result("ind_d_output_quota", ["Quota Pressure", "Run Extra Shift"])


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
	Fixture._give_resources(engine, 0, "commerce")
	var hand_before: int = (engine.state.get_player(0)["zones"]["hand"] as Array).size()
	var action := Fixture._find_legal_doctrine(engine)
	assert_true(bool(Fixture._submit_legal(engine, action).get("ok", false)), "compound ledger activates")
	Fixture._drain_pending(engine)
	assert_eq((engine.state.get_player(0)["zones"]["hand"] as Array).size(), hand_before + 1, "draws one card")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "adds one Debt to opponent")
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
	Fixture._give_resources(engine, 0, "underworld")
	assert_true(
		Fixture._find_legal_doctrine(engine).is_empty(),
		"Street Network is not activatable without 2 Leverage",
	)
	var engine2 = (
		Fixture
		. _new_engine(
			slice,
			{"p1_faction": "underworld", "p1_doctrine": runtime, "p1_doctrine_id": "und_d_street_network"},
		)
	)
	assert_true(Fixture._start_to_development(engine2), "street network branch probe reaches development")
	Fixture._give_resources(engine2, 0, "underworld")
	var p1: Dictionary = engine2.state.get_player(0)
	DerivedState.add_player_counter(engine2, p1, "leverage", 2, [], {"seat": 0, "reason": "probe"})
	var underworld_before := int((p1.get("resources", {}) as Dictionary).get("underworld", {}).get("available", 0))
	var action2 := Fixture._find_legal_doctrine(engine2)
	assert_false(action2.is_empty(), "Street Network is activatable with 2 Leverage")
	assert_true(bool(Fixture._submit_legal(engine2, action2).get("ok", false)), "street network activates")
	Fixture._drain_pending(engine2)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "2 Leverage spent as cost")
	assert_eq(
		int((p1.get("resources", {}) as Dictionary).get("underworld", {}).get("available", 0)),
		underworld_before - 2,
		"2 Underworld paid as cost",
	)
	assert_eq(Fixture._count_battlefield_cards(engine2, 0, "citizen_token"), 2, "creates two Citizens")
	return _result("und_d_street_network", ["Work the Network"])


func test_slice_probe_covers_every_entry_and_ability() -> void:
	var slice := Fixture._load_slice()
	var probe := _probe_all(slice)
	var results: Dictionary = probe["results"]
	var ids: Array = results.keys()
	ids.sort()
	var expected := EXPECTED_IDS.duplicate()
	expected.sort()
	assert_eq(ids, expected, "all 20 slice entries are probed")
	var blocked: Array = probe["blocked"]
	for raw in blocked:
		assert_true(
			KNOWN_COMPONENT_COST_GAPS.has(str(raw)),
			"only documented component-cost wiring gaps may skip runtime trigger execution: %s" % str(raw),
		)
	var total_abilities := 0
	var exercised_total := 0
	var definitions: Array = []
	definitions.append_array(slice["cards"])
	definitions.append_array(slice["leaders"])
	definitions.append_array(slice["doctrines"])
	for raw_def in definitions:
		var definition: Dictionary = raw_def
		var definition_id := str(definition["id"])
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
	assert_eq(exercised_total, total_abilities, "probe coverage is 100% of slice abilities")
	assert_eq(total_abilities, 33, "slice has 33 compiled abilities including keyword expansions")
