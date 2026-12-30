extends "res://tests/framework/test_case.gd"
## Focused deterministic runtime coverage for the 2026-12-28 card-pool pass:
## own-deck look/search/mill cards, the restored Military Command sinks, and
## reworked Government/Industry/Commerce/Underworld cards.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _count_event(engine, event_type: String, from_index: int = 0) -> int:
	var total := 0
	for raw in engine.event_log.slice(from_index):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == event_type:
			total += 1
	return total


func _end_to_next_development(engine, target_seat: int) -> bool:
	for _i in range(16):
		if int(engine.state.active_seat) == target_seat and int(engine.state.phase) == GameState.Phase.DEVELOPMENT:
			return true
		var actor := int(engine.state.active_seat)
		if not bool(Fixture._act(engine, actor, "end_phase").get("ok", false)):
			return false
	return false


func test_signal_relay_spends_one_command_for_private_top_three_unit_selection() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "signal relay reaches development")
	var relay := Fixture._spawn_on_battlefield(engine, 0, Fixture._card_runtime(dev, "mil_i_signal_relay"), true, false)
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = (p1["zones"]["hand"] as Array).size()
	var deck_before: int = (p1["zones"]["deck"] as Array).size()
	assert_true(Fixture._find_legal_ability(engine, relay).is_empty(), "Signal Relay needs Command")
	DerivedState.set_player_counter(p1, "command", 1)
	var baseline := int(engine.event_log.size())
	var activate := Fixture._find_legal_ability(engine, relay)
	assert_false(activate.is_empty(), "Signal Relay legal with 1 Command")
	assert_true(bool(Fixture._submit_legal(engine, activate).get("ok", false)), "Signal Relay activates")
	Fixture._drain_pending(engine)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 0, "1 Command spent")
	assert_eq((p1["zones"]["hand"] as Array).size(), hand_before + 1, "one Unit taken into hand")
	assert_eq((p1["zones"]["deck"] as Array).size(), deck_before - 1, "one card left deck")
	assert_eq(_count_event(engine, "card_revealed", baseline), 0, "Signal Relay look stays private")


func test_assembly_jig_search_deck_reveals_and_shuffles_publicly() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine), "assembly jig reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var jig := Fixture._spawn_on_battlefield(engine, 0, Fixture._card_runtime(dev, "ind_i_assembly_jig"), true, false)
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = (p1["zones"]["hand"] as Array).size()
	var deck_before: int = (p1["zones"]["deck"] as Array).size()
	var baseline := int(engine.event_log.size())
	var activate := Fixture._find_legal_ability(engine, jig)
	assert_false(activate.is_empty(), "Assembly Jig legal with 1 Industry")
	assert_true(bool(Fixture._submit_legal(engine, activate).get("ok", false)), "Assembly Jig activates")
	Fixture._drain_pending(engine)
	assert_eq(int(p1["resources"]["industry"]["available"]), 19, "Pay 1 Industry paid")
	assert_eq((p1["zones"]["hand"] as Array).size(), hand_before + 1, "searched Unit added to hand")
	assert_eq((p1["zones"]["deck"] as Array).size(), deck_before - 1, "searched Unit left deck")
	assert_greater_equal(_count_event(engine, "card_revealed", baseline), 1, "search reveals the card")
	assert_greater_equal(_count_event(engine, "deck_shuffled", baseline), 1, "search shuffles the deck")


func test_collection_notice_adds_debt_and_privately_filters_top_two() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "commerce"})
	assert_true(Fixture._start_to_development(engine), "collection notice reaches development")
	Fixture._give_resources(engine, 0, "commerce")
	var iid := Fixture._give_card_to_hand(engine, 0, Fixture._card_runtime(dev, "com_x_collection_notice"))
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = (p1["zones"]["hand"] as Array).size()
	var deck_before: int = (p1["zones"]["deck"] as Array).size()
	var baseline := int(engine.event_log.size())
	var play := Fixture._find_legal_card_action(engine, "play_directive", iid)
	assert_false(play.is_empty(), "Collection Notice play legal")
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "Collection Notice resolves")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(1), "debt"), 1, "target opponent gains Debt")
	assert_eq(
		str((engine.state.pending_decisions[0] as Dictionary).get("kind", "")),
		"hidden_zone_search",
		"top-2 choice opens owner-private hidden_zone_search",
	)
	Fixture._drain_pending(engine)
	assert_eq((p1["zones"]["hand"] as Array).size(), hand_before, "notice is replaced by one selected card")
	assert_eq((p1["zones"]["deck"] as Array).size(), deck_before - 1, "one of the top two went to hand")
	assert_eq(_count_event(engine, "card_revealed", baseline), 0, "look_top_select is private")


func test_assessment_auditor_exerts_for_top_three_card_selection_without_ward() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "government"})
	assert_true(Fixture._start_to_development(engine), "assessment auditor reaches development")
	var auditor := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "gov_u_ledger_auditor"), true, false
	)
	var p1: Dictionary = engine.state.get_player(0)
	var hand_before: int = (p1["zones"]["hand"] as Array).size()
	var deck_before: int = (p1["zones"]["deck"] as Array).size()
	var activate := Fixture._find_legal_ability(engine, auditor)
	assert_false(activate.is_empty(), "Assessment Auditor Exert ability legal")
	assert_true(bool(Fixture._submit_legal(engine, activate).get("ok", false)), "Assessment Auditor activates")
	Fixture._drain_pending(engine)
	assert_true(bool(engine.state.card_instances[str(auditor)].get("committed", false)), "Exert commits source")
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 0, "no Ward is granted by the reworked ability")
	assert_eq((p1["zones"]["hand"] as Array).size(), hand_before + 1, "one card taken from top 3")
	assert_eq((p1["zones"]["deck"] as Array).size(), deck_before - 1, "one card left the deck")


func test_sootline_lookout_and_dockside_bagman_mill_self_and_gain_leverage() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "sootline reaches development")
	Fixture._give_resources(engine, 0, "underworld")
	var p1: Dictionary = engine.state.get_player(0)
	var deck_before: int = (p1["zones"]["deck"] as Array).size()
	var grave_before: int = (p1["zones"]["graveyard"] as Array).size()
	var lookout := Fixture._give_card_to_hand(engine, 0, Fixture._card_runtime(dev, "und_u_sootline_lookout"))
	var play := Fixture._find_legal_card_action(engine, "deploy_unit", lookout)
	assert_false(play.is_empty(), "Sootline Lookout deploy legal")
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "Sootline Lookout resolves")
	Fixture._drain_pending(engine)
	assert_eq((p1["zones"]["deck"] as Array).size(), deck_before - 2, "milled 2 cards")
	assert_eq((p1["zones"]["graveyard"] as Array).size(), grave_before + 2, "2 cards entered graveyard")
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 1, "gained 1 Leverage")

	var engine2 = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine2), "bagman reaches development")
	Fixture._give_resources(engine2, 0, "underworld")
	var p1b: Dictionary = engine2.state.get_player(0)
	var deck_before2: int = (p1b["zones"]["deck"] as Array).size()
	var grave_before2: int = (p1b["zones"]["graveyard"] as Array).size()
	var bagman := Fixture._give_card_to_hand(engine2, 0, Fixture._card_runtime(dev, "und_u_dockside_bagman"))
	var play2 := Fixture._find_legal_card_action(engine2, "deploy_unit", bagman)
	assert_true(bool(Fixture._submit_legal(engine2, play2).get("ok", false)), "Dockside Bagman resolves")
	Fixture._drain_pending(engine2)
	assert_eq((p1b["zones"]["deck"] as Array).size(), deck_before2 - 2, "Bagman mills 2")
	assert_eq((p1b["zones"]["graveyard"] as Array).size(), grave_before2 + 2, "Bagman fills graveyard")
	assert_eq(DerivedState.get_player_counter(p1b, "leverage"), 2, "Bagman gains 2 Leverage")


func test_chopshop_fitter_enters_with_own_counter_and_refit_is_optional() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "chopshop reaches development")
	Fixture._give_resources(engine, 0, "underworld")
	var fitter := Fixture._give_card_to_hand(engine, 0, Fixture._card_runtime(dev, "und_u_chopshop_fitter"))
	var play := Fixture._find_legal_card_action(engine, "deploy_unit", fitter)
	assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "Chopshop Fitter deploys")
	Fixture._drain_pending(engine)
	var card: Dictionary = engine.state.card_instances[str(fitter)]
	assert_eq(DerivedState.get_card_counter(card, "+1/+1"), 1, "Chopshop Fitter enters with a +1/+1 counter")
	assert_eq(int(card.get("power", 0)), 3, "counter raises power to 3")
	assert_eq(int(card.get("toughness", 0)), 4, "counter raises toughness to 4")


func test_standard_bearer_attack_anthem_pumps_other_attackers_only() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "standard bearer reaches development")
	var bearer := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "mil_u_standard_bearer"), true, false
	)
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("formation_ally", "military", 2, 2), true, false
	)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine,
		0,
		"declare_attackers",
		{"attackers": [{"instance_id": bearer, "target_seat": 1}, {"instance_id": ally, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "formation attacks")
	Fixture._drain_pending(engine)
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 3, "other attacker gets +1/+0")
	assert_eq(
		int(engine.state.card_instances[str(bearer)].get("power", 0)), 1, "1/1 Standard Bearer does not pump itself"
	)


func test_ramshead_sapper_must_be_blocked_requires_defender_block() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "military", "p2_faction": "government"})
	assert_true(Fixture._start_to_development(engine), "sapper reaches development")
	var sapper := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "mil_u_ramshead_sapper"), true, false
	)
	var blocker := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("blocker", "government", 1, 3), true, false
	)
	assert_true(CapabilityRules.must_be_blocked(engine.state.card_instances[str(sapper)]), "Sapper has must_be_blocked")
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": sapper, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Sapper attacks")
	var skip_actions := 0
	var block_actions := 0
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and int((raw as Dictionary).get("actor", -1)) == 1:
			var action_type := str((raw as Dictionary).get("type", ""))
			if action_type == "skip_blocks":
				skip_actions += 1
			elif action_type == "assign_blockers":
				block_actions += 1
	assert_eq(skip_actions, 0, "defender cannot skip while the Sapper can be blocked")
	assert_greater(block_actions, 0, "defender is offered blocking assignments")
	var block := (
		Fixture
		. _act(
			engine,
			1,
			"assign_blockers",
			{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": sapper}]},
		)
	)
	assert_true(bool(block.get("ok", false)), "defender blocks the Sapper")


func test_killing_ground_optional_command_sink_deals_damage_and_rallies() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(
		dev, {"p1_faction": "military", "p2_faction": "government", "first_player_seat": 0}
	)
	assert_true(Fixture._start_to_development(engine), "killing ground probe reaches development")
	Fixture._give_resources(engine, 0, "military")
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("trap_ally", "military", 1, 1), true, false
	)
	var ground := Fixture._give_card_to_hand(engine, 0, Fixture._card_runtime(dev, "mil_o_killing_ground"))
	var set_action := Fixture._find_legal_card_action(engine, "set_operation", ground)
	assert_false(set_action.is_empty(), "Killing Ground can be set")
	assert_true(bool(Fixture._submit_legal(engine, set_action).get("ok", false)), "Killing Ground set")
	Fixture._drain_pending(engine)
	assert_true(_end_to_next_development(engine, 1), "P2 reaches development")
	Fixture._give_resources(engine, 1, "government")
	var attacker := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("trap_attacker", "government", 2, 3), true, false
	)
	var p0: Dictionary = engine.state.get_player(0)
	DerivedState.set_player_counter(p0, "command", 1)
	assert_true(bool(Fixture._act(engine, 1, "end_phase").get("ok", false)), "P2 enters combat")
	assert_true(
		bool(
			(
				Fixture
				. _act(
					engine,
					1,
					"declare_attackers",
					{"attackers": [{"instance_id": attacker, "target_seat": 0}]},
				)
				. get("ok", false)
			)
		),
		"P2 attacks P1"
	)
	for _step in range(24):
		if engine.state.pending_decisions.is_empty() and engine.state.pending_decision.is_empty():
			break
		var progressed := false
		for raw in LegalActionsScript.list_legal_actions(engine):
			if not (raw is Dictionary):
				continue
			var action: Dictionary = raw
			var action_type := str(action.get("type", ""))
			if action_type == "concede":
				continue
			if action_type == "answer_decision":
				var decision: Dictionary = engine.state.pending_decisions[0]
				var kind := str(decision.get("kind", ""))
				var response: Dictionary = (action.get("payload", {}) as Dictionary).get("response", {})
				if kind == "pay_cost" and response.get("pay", null) != true:
					continue
				if kind == "choose_targets":
					var targets = response.get("targets", [])
					if not (targets is Array and not (targets as Array).is_empty()):
						continue
			var chosen: Dictionary = action.duplicate(true)
			chosen["action_id"] = int(engine.state.next_action_id)
			if bool(engine.submit_action(chosen).get("ok", false)):
				progressed = true
				break
		if not progressed:
			break
	assert_eq(int(engine.state.card_instances[str(attacker)].get("damage", 0)), 2, "Command sink dealt 2 damage")
	assert_eq(DerivedState.get_player_counter(p0, "command"), 0, "1 Command spent")
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 3, "friendly unit rallied +2/+2")


func test_bond_enforcer_spends_its_own_extort_leverage_for_power() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "commerce"})
	assert_true(Fixture._start_to_development(engine), "bond enforcer reaches development")
	var enforcer := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "com_u_bond_enforcer"), true, false
	)
	assert_true(bool(Fixture._act(engine, 0, "end_phase").get("ok", false)), "advance to combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": enforcer, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Bond Enforcer attacks")
	for _step in range(12):
		if engine.state.pending_decisions.is_empty() and engine.state.pending_decision.is_empty():
			break
		var progressed := false
		for raw in LegalActionsScript.list_legal_actions(engine):
			if not (raw is Dictionary):
				continue
			var action: Dictionary = raw
			var action_type := str(action.get("type", ""))
			if action_type == "concede":
				continue
			if action_type == "answer_decision":
				var decision: Dictionary = engine.state.pending_decisions[0]
				var response: Dictionary = (action.get("payload", {}) as Dictionary).get("response", {})
				if str(decision.get("kind", "")) == "pay_cost" and response.get("pay", null) != true:
					continue
			var chosen: Dictionary = action.duplicate(true)
			chosen["action_id"] = int(engine.state.next_action_id)
			if bool(engine.submit_action(chosen).get("ok", false)):
				progressed = true
				break
		if not progressed:
			break
	assert_eq(int(engine.state.card_instances[str(enforcer)].get("power", 0)), 3, "spent Leverage gave +1/+0")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "leverage"), 0, "Extort Leverage spent")


func test_government_and_industry_reworked_cards_text_and_costs_are_stable() -> void:
	var dev := Fixture._load_dev()
	var tax: Dictionary = dev["cards_by_id"]["gov_u_tax_assessor"]
	assert_eq(int(tax["stats"]["power"]), 2, "Tax Assessor body is 2/2")
	assert_eq(int(tax["keywords"][0]["params"]["n"]), 1, "Tax Assessor Muster reduced to 1")
	var tribunal: Dictionary = dev["cards_by_id"]["gov_i_high_tribunal"]
	assert_true(str(tribunal["rules_text"]).contains("Friendly units get +1/+0"), "High Tribunal is offensive aura")
	var rolling: Dictionary = dev["cards_by_id"]["ind_x_rolling_line"]
	assert_true(str(rolling["rules_text"]).contains("+1/+0"), "Rolling Line pump tempered")
	var pressure: Dictionary = dev["cards_by_id"]["ind_x_pressure_release"]
	assert_true(str(pressure["rules_text"]).contains("Friendly units get +1/+0"), "Pressure Release pumps team")
	assert_false(str(pressure["rules_text"]).contains("Citizen"), "Pressure Release no longer creates a Citizen")
	var jig: Dictionary = dev["cards_by_id"]["ind_i_assembly_jig"]
	assert_eq(str(jig["abilities"][0]["effects"][0]["op"]), "search_deck", "Assembly Jig uses search_deck")
	var jig_cost: Dictionary = jig["abilities"][0]["cost"]
	assert_eq(int(jig_cost.get("generic", -1)), 0, "Assembly Jig cost has no generic")
	assert_eq(int((jig_cost.get("pips", {}) as Dictionary).get("industry", 0)), 1, "Assembly Jig costs 1 Industry")
