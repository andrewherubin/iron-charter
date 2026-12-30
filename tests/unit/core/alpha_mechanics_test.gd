extends "res://tests/framework/test_case.gd"
## Curated real-engine behavior coverage for newer Gen-1 reset alpha
## constructs: Leverage-gated start triggers, optional Leverage pin Operations,
## token-only Leader auras, spend_counter Command/Leverage sinks, Foreclosure /
## Arrears Debt-threshold conditions, optional may costs, and Reprisal text.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _answer_actions(engine) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "answer_decision":
			out.append(raw)
	return out


func _drain_all(engine, preferred: Dictionary = {}) -> void:
	for _step in range(64):
		if not engine.state.pending_decisions.is_empty():
			var decision: Dictionary = engine.state.pending_decisions[0] as Dictionary
			var kind := str(decision.get("kind", ""))
			var chosen: Dictionary = {}
			var answers := _answer_actions(engine)
			for raw in answers:
				var action: Dictionary = raw
				if int(action.get("actor", -1)) != int(decision.get("seat", engine.state.active_seat)):
					continue
				var response: Dictionary = (action.get("payload", {}) as Dictionary).get("response", {})
				var matched := false
				if kind == "confirm":
					matched = response.get("accepted", null) == bool(preferred.get("confirm", true))
				elif kind == "pay_cost":
					matched = response.get("pay", null) == bool(preferred.get("pay", true))
				elif kind == "choose_targets":
					var targets = response.get("targets", [])
					matched = targets is Array and not (targets as Array).is_empty()
				elif kind == "choose_cards" or kind == "hidden_zone_search":
					var ids = response.get("instance_ids", [])
					var desired: Array = preferred.get("choose_cards", [])
					matched = (
						(ids is Array and ids == desired)
						if not desired.is_empty()
						else (ids is Array and not (ids as Array).is_empty())
					)
				elif kind in ["choose_mode", "order_items"]:
					matched = true
				if matched:
					chosen = action
					break
			if chosen.is_empty() and not answers.is_empty():
				chosen = answers[0]
			if chosen.is_empty():
				return
			var a: Dictionary = chosen.duplicate(true)
			a["action_id"] = int(engine.state.next_action_id)
			if not bool(engine.submit_action(a).get("ok", false)):
				return
			continue
		if not engine.state.pending_decision.is_empty():
			var pending: Dictionary = engine.state.pending_decision
			var ptype := str(pending.get("type", ""))
			var wanted := []
			if ptype == "ability_trigger":
				wanted = ["resolve_trigger"]
			elif ptype == "operation_trigger":
				wanted = ["resolve_operation", "resolve_trigger"]
			elif ptype == "trigger_order":
				wanted = ["order_triggers"]
			var picked: Dictionary = {}
			for raw_action in LegalActionsScript.list_legal_actions(engine):
				if not (raw_action is Dictionary):
					continue
				var action2: Dictionary = raw_action
				if str(action2.get("type", "")) == "concede":
					continue
				if wanted.has(str(action2.get("type", ""))):
					picked = action2
					break
			if picked.is_empty():
				return
			var b: Dictionary = picked.duplicate(true)
			b["action_id"] = int(engine.state.next_action_id)
			if not bool(engine.submit_action(b).get("ok", false)):
				return
			continue
		break


func _set_counter(engine, seat: int, counter: String, value: int) -> void:
	DerivedState.set_player_counter(engine.state.get_player(seat), counter, value)


func _trigger_turn_started(engine, seat: int = 0) -> void:
	var events: Array = []
	TriggerSystem.trigger_event(engine, "turn_started", [seat], {"active_seat": seat}, events)


func test_cipher_wire_leverage_gated_start_trigger_and_sabotage_sink() -> void:
	var dev := Fixture._load_dev()
	var wire_rt := Fixture._card_runtime(dev, "und_i_cipher_wire")
	var engine = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "cipher wire probe reaches development")
	var wire := Fixture._spawn_on_battlefield(engine, 0, wire_rt, true, false)
	# Start trigger requires 3+ Leverage.
	_trigger_turn_started(engine, 0)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 0, "no Citizen below 3 Leverage")
	_set_counter(engine, 0, "leverage", 3)
	_trigger_turn_started(engine, 0)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "3 Leverage creates a Citizen")
	# Sabotage sink requires 3 Leverage and an opposing Infrastructure target.
	_set_counter(engine, 0, "leverage", 0)
	var opp_infra = (
		Fixture
		. _spawn_on_battlefield(
			engine,
			1,
			Fixture._card_runtime(dev, "gov_i_assessment_bureau"),
			true,
			false,
		)
	)
	assert_true(Fixture._find_legal_ability(engine, wire).is_empty(), "Cut the Wire illegal without 3 Leverage")
	_set_counter(engine, 0, "leverage", 3)
	var cut := Fixture._find_legal_ability(engine, wire)
	assert_false(cut.is_empty(), "Cut the Wire legal with 3 Leverage and target")
	assert_true(bool(Fixture._submit_legal(engine, cut).get("ok", false)), "Cut the Wire resolves")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "leverage"), 0, "3 Leverage spent")
	assert_false(
		(engine.state.get_player(1)["zones"]["battlefield"] as Array).has(opp_infra),
		"opposing Infrastructure destroyed",
	)


func test_dockboss_sable_token_aura_and_token_death_leverage() -> void:
	var dev := Fixture._load_dev()
	var sable_rt := Fixture._leader_runtime(dev, "und_l_dockboss_sable")
	var engine = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "sable probe reaches development")
	var sable := Fixture._spawn_on_battlefield(engine, 0, sable_rt, true, false)
	var non_token = Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("sable_probe_unit", "underworld", 1, 1), true, false
	)
	var token_events: Array = []
	(
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{"op": "create_token", "token": "citizen_token", "count": 2, "controller": "controller"},
			{},
			token_events,
			{"source_instance_id": sable},
		)
	)
	StatEffects.recompute(engine)
	var tokens: Array = []
	for raw_iid in engine.state.get_player(0)["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if str(card.get("card_id", "")) == "citizen_token":
			tokens.append(int(raw_iid))
	assert_eq(tokens.size(), 2, "two Citizen tokens on battlefield")
	assert_eq(int(engine.state.card_instances[str(int(tokens[0]))].get("power", 0)), 2, "Sable buffs token power +1")
	assert_eq(
		int(engine.state.card_instances[str(int(tokens[0]))].get("toughness", 0)),
		1,
		"Sable does not buff token toughness",
	)
	assert_eq(
		int(engine.state.card_instances[str(non_token)].get("power", 0)),
		1,
		"Sable token-only aura ignores non-token units",
	)
	assert_true(Fixture._find_legal_ability(engine, sable).is_empty(), "Sable has no activated ability")
	var destroy_events: Array = []
	Checkpoint.destroy_nonleader(engine, engine.state.get_player(0), int(tokens[0]), destroy_events, "test")
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	_drain_all(engine)
	assert_eq(
		DerivedState.get_player_counter(engine.state.get_player(0), "leverage"),
		1,
		"first friendly token destroyed gains 1 Leverage",
	)
	var destroy_events2: Array = []
	Checkpoint.destroy_nonleader(engine, engine.state.get_player(0), int(tokens[1]), destroy_events2, "test")
	var resolve_events2: Array = []
	engine._resolve_pending_triggers(resolve_events2)
	_drain_all(engine)
	assert_eq(
		DerivedState.get_player_counter(engine.state.get_player(0), "leverage"),
		1,
		"second friendly token destroyed same turn gains no extra Leverage",
	)


func test_command_spend_counter_abilities_signal_relay_and_siege_bombard() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "command sink probe reaches development")
	var relay := Fixture._spawn_on_battlefield(engine, 0, Fixture._card_runtime(dev, "mil_i_signal_relay"), true, false)
	assert_true(Fixture._find_legal_ability(engine, relay).is_empty(), "Signal Relay illegal without Command")
	_set_counter(engine, 0, "command", 1)
	var hand_before: int = (engine.state.get_player(0)["zones"]["hand"] as Array).size()
	var deck_before: int = (engine.state.get_player(0)["zones"]["deck"] as Array).size()
	var relay_action := Fixture._find_legal_ability(engine, relay)
	assert_false(relay_action.is_empty(), "Signal Relay legal with 1 Command")
	assert_true(bool(Fixture._submit_legal(engine, relay_action).get("ok", false)), "Signal Relay looks at top cards")
	_drain_all(engine)
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "command"), 0, "1 Command spent")
	assert_eq((engine.state.get_player(0)["zones"]["hand"] as Array).size(), hand_before + 1, "one Unit taken to hand")
	assert_eq((engine.state.get_player(0)["zones"]["deck"] as Array).size(), deck_before - 1, "one card left deck")
	var revealed_for_relay := 0
	for raw_event in engine.event_log:
		if raw_event is Dictionary and str((raw_event as Dictionary).get("type", "")) == "card_revealed":
			revealed_for_relay += 1
	assert_eq(revealed_for_relay, 0, "Signal Relay look_top_select stays private (no card_revealed)")

	var bombard_engine = Fixture._new_engine(dev, {"p1_faction": "military"})
	assert_true(Fixture._start_to_development(bombard_engine), "bombard probe reaches development")
	var bombard := Fixture._spawn_on_battlefield(
		bombard_engine, 0, Fixture._card_runtime(dev, "mil_u_siege_bombard"), true, false
	)
	var target := Fixture._spawn_on_battlefield(
		bombard_engine, 1, Fixture._unit_runtime("bombard_target", "government", 1, 5), true, false
	)
	assert_true(
		Fixture._find_legal_ability(bombard_engine, bombard).is_empty(), "Siege Bombard illegal without Command"
	)
	_set_counter(bombard_engine, 0, "command", 2)
	var bombard_action := Fixture._find_legal_ability(bombard_engine, bombard)
	assert_false(bombard_action.is_empty(), "Siege Bombard legal with 2 Command")
	assert_true(bool(Fixture._submit_legal(bombard_engine, bombard_action).get("ok", false)), "Siege Bombard resolves")
	assert_eq(DerivedState.get_player_counter(bombard_engine.state.get_player(0), "command"), 0, "2 Command spent")
	assert_eq(int(bombard_engine.state.card_instances[str(target)].get("damage", 0)), 2, "2 damage dealt to unit")


func test_leverage_spend_counter_sinks_tallyhouse_backroom_and_long_ledger() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(engine), "leverage sink probe reaches development")
	var enforcer := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "und_u_tallyhouse_enforcer"), true, false
	)
	var target := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("tally_target", "government", 1, 5), true, false
	)
	assert_true(Fixture._find_legal_ability(engine, enforcer).is_empty(), "Tallyhouse illegal without 3 Leverage")
	_set_counter(engine, 0, "leverage", 3)
	var enforcer_action := Fixture._find_legal_ability(engine, enforcer)
	assert_false(enforcer_action.is_empty(), "Tallyhouse legal with 3 Leverage")
	assert_true(bool(Fixture._submit_legal(engine, enforcer_action).get("ok", false)), "Tallyhouse resolves")
	assert_eq(DerivedState.get_player_counter(engine.state.get_player(0), "leverage"), 0, "3 Leverage spent")
	assert_eq(int(engine.state.card_instances[str(target)].get("damage", 0)), 3, "3 damage dealt")

	var ledger_engine = Fixture._new_engine(dev, {"p1_faction": "underworld"})
	assert_true(Fixture._start_to_development(ledger_engine), "backroom probe reaches development")
	var ledger := Fixture._spawn_on_battlefield(
		ledger_engine, 0, Fixture._card_runtime(dev, "und_i_backroom_ledger"), true, false
	)
	var pin_target := Fixture._spawn_on_battlefield(
		ledger_engine, 1, Fixture._unit_runtime("pin_target", "government", 1, 3), true, false
	)
	assert_true(Fixture._find_legal_ability(ledger_engine, ledger).is_empty(), "Backroom illegal without Leverage")
	_set_counter(ledger_engine, 0, "leverage", 2)
	var pin_action := Fixture._find_legal_ability(ledger_engine, ledger)
	assert_false(pin_action.is_empty(), "Backroom legal with 2 Leverage")
	assert_true(bool(Fixture._submit_legal(ledger_engine, pin_action).get("ok", false)), "Backroom pins")
	assert_true(
		DerivedState.has_status(ledger_engine.state.card_instances[str(pin_target)], DerivedState.STATUS_PINNED),
		"target pinned",
	)
	assert_eq(DerivedState.get_player_counter(ledger_engine.state.get_player(0), "leverage"), 0, "2 Leverage spent")

	var long_ledger_rt := Fixture._doctrine_runtime(dev, "und_d_long_ledger")
	var doctrine_engine = (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": "underworld",
				"p1_doctrine": long_ledger_rt,
				"p1_doctrine_id": "und_d_long_ledger",
			},
		)
	)
	assert_true(Fixture._start_to_development(doctrine_engine), "long ledger probe reaches development")
	Fixture._give_resources(doctrine_engine, 0, "underworld")
	assert_true(Fixture._find_legal_doctrine(doctrine_engine).is_empty(), "passive Long Ledger offers no activation")
	_set_counter(doctrine_engine, 0, "leverage", 2)
	var spend_events: Array = []
	(
		PlayerCounters
		. spend_counter(
			doctrine_engine,
			0,
			doctrine_engine.state.get_player(0),
			"leverage",
			1,
			spend_events,
		)
	)
	var resolve_events: Array = []
	doctrine_engine._resolve_pending_triggers(resolve_events)
	_drain_all(doctrine_engine)
	assert_eq(
		DerivedState.get_player_counter(doctrine_engine.state.get_player(0), "leverage"),
		1,
		"1 Leverage spent",
	)
	assert_eq(int(doctrine_engine.state.get_player(1)["life"]), 23, "first Leverage spend hurts each opponent once")
	(
		PlayerCounters
		. spend_counter(
			doctrine_engine,
			0,
			doctrine_engine.state.get_player(0),
			"leverage",
			1,
			spend_events,
		)
	)
	doctrine_engine._resolve_pending_triggers(resolve_events)
	_drain_all(doctrine_engine)
	assert_eq(int(doctrine_engine.state.get_player(1)["life"]), 23, "second Leverage spend same turn no extra loss")


func test_foreclosure_and_arrears_debt_threshold_conditions() -> void:
	var dev := Fixture._load_dev()
	# Arrears Adjudicator: gate fails at 1 Debt, succeeds at 2 Debt (the Debt cap).
	for debt_value in [1, 2]:
		var engine = Fixture._new_engine(dev, {"p1_faction": "commerce"})
		assert_true(Fixture._start_to_development(engine), "arrears probe reaches development")
		Fixture._give_resources(engine, 0, "commerce")
		var adjudicator := Fixture._spawn_on_battlefield(
			engine, 0, Fixture._card_runtime(dev, "com_u_arrears_adjudicator"), true, false
		)
		var enemy := Fixture._spawn_on_battlefield(
			engine, 1, Fixture._unit_runtime("arrears_enemy", "military", 2, 4), true, false
		)
		_set_counter(engine, 1, "debt", debt_value)
		var action := Fixture._find_legal_ability(engine, adjudicator)
		assert_false(action.is_empty(), "Arrears activation legal with %d Debt" % debt_value)
		assert_true(bool(Fixture._submit_legal(engine, action).get("ok", false)), "Arrears resolves")
		var enemy_alive: bool = (engine.state.get_player(1)["zones"]["battlefield"] as Array).has(enemy)
		assert_eq(enemy_alive, debt_value < 2, "Arrears destruction matches 2+ Debt gate")
	# Receivership Order: always makes a Citizen, destroys only at 2+ Debt.
	for debt_value2 in [1, 2]:
		var directive_engine = Fixture._new_engine(dev, {"p1_faction": "commerce"})
		assert_true(Fixture._start_to_development(directive_engine), "receivership probe reaches development")
		Fixture._give_resources(directive_engine, 0, "commerce")
		var card_iid := Fixture._give_card_to_hand(
			directive_engine, 0, Fixture._card_runtime(dev, "com_x_receivership_order")
		)
		var target := Fixture._spawn_on_battlefield(
			directive_engine, 1, Fixture._unit_runtime("receivership_enemy", "military", 2, 4), true, false
		)
		_set_counter(directive_engine, 1, "debt", debt_value2)
		var play := Fixture._find_legal_card_action(directive_engine, "play_directive", card_iid)
		assert_false(play.is_empty(), "Receivership Order play legal")
		assert_true(bool(Fixture._submit_legal(directive_engine, play).get("ok", false)), "Receivership resolves")
		assert_eq(
			Fixture._count_battlefield_cards(directive_engine, 0, "citizen_token"),
			1,
			"Receivership Order always creates a Citizen",
		)
		var target_alive: bool = (directive_engine.state.get_player(1)["zones"]["battlefield"] as Array).has(target)
		assert_eq(target_alive, debt_value2 < 2, "Receivership destruction matches 2+ Debt gate")


func test_counting_house_debt_trigger_and_ledger_auditor_debt_payoff() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "commerce"})
	assert_true(Fixture._start_to_development(engine), "counting house probe reaches development")
	Fixture._spawn_on_battlefield(engine, 0, Fixture._card_runtime(dev, "com_i_counting_house"), true, false)
	var target := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("counting_house_target", "commerce", 1, 1), true, false
	)
	var debt_events: Array = []
	DebtHook.add_debt(engine, 0, 1, 1, debt_events, {"cause": "probe"})
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	_drain_all(engine)
	assert_eq(
		DerivedState.get_card_counter(engine.state.card_instances[str(target)], "+1/+1"),
		1,
		"first Debt given -> +1/+1 counter on target friendly unit",
	)
	DebtHook.add_debt(engine, 0, 1, 1, debt_events, {"cause": "probe"})
	engine._resolve_pending_triggers(resolve_events)
	_drain_all(engine)
	assert_eq(
		DerivedState.get_card_counter(engine.state.card_instances[str(target)], "+1/+1"),
		1,
		"Counting House trigger is once each turn",
	)

	var auditor_engine = Fixture._new_engine(dev, {"p1_faction": "commerce"})
	assert_true(Fixture._start_to_development(auditor_engine), "ledger auditor probe reaches development")
	Fixture._give_resources(auditor_engine, 0, "commerce")
	var auditor := Fixture._spawn_on_battlefield(
		auditor_engine, 0, Fixture._card_runtime(dev, "com_u_ledger_auditor"), true, false
	)
	var notice := Fixture._give_card_to_hand(auditor_engine, 0, Fixture._card_runtime(dev, "com_x_collection_notice"))
	var notice_play := Fixture._find_legal_card_action(auditor_engine, "play_directive", notice)
	assert_false(notice_play.is_empty(), "Collection Notice play legal")
	assert_true(bool(Fixture._submit_legal(auditor_engine, notice_play).get("ok", true)), "Collection Notice resolves")
	_drain_all(auditor_engine)
	assert_eq(DerivedState.get_player_counter(auditor_engine.state.get_player(1), "debt"), 1, "opponent gains Debt")
	assert_eq(
		DerivedState.get_card_counter(auditor_engine.state.card_instances[str(auditor)], "+1/+1"),
		1,
		"giving an opponent Debt adds a +1/+1 counter",
	)


func test_fire_mission_optional_may_cost_and_quiet_knock_optional_leverage_pin() -> void:
	var dev := Fixture._load_dev()
	# Fire Mission: base 2 damage; optional spend 2 Command for +1/+1 team buff.
	for command_value in [0, 1]:
		var engine = Fixture._new_engine(dev, {"p1_faction": "military"})
		assert_true(Fixture._start_to_development(engine), "fire mission probe reaches development")
		Fixture._give_resources(engine, 0, "military")
		var directive := Fixture._give_card_to_hand(engine, 0, Fixture._card_runtime(dev, "mil_x_fire_mission"))
		var ally := Fixture._spawn_on_battlefield(
			engine, 0, Fixture._unit_runtime("fire_mission_ally", "military", 1, 1), true, false
		)
		var enemy := Fixture._spawn_on_battlefield(
			engine, 1, Fixture._unit_runtime("fire_mission_enemy", "government", 1, 4), true, false
		)
		_set_counter(engine, 0, "command", command_value)
		var play := Fixture._find_legal_card_action(engine, "play_directive", directive)
		assert_false(play.is_empty(), "Fire Mission play legal")
		assert_true(bool(Fixture._submit_legal(engine, play).get("ok", false)), "Fire Mission resolves")
		_drain_all(engine, {"pay": true})
		assert_eq(int(engine.state.card_instances[str(enemy)].get("damage", 0)), 3, "Fire Mission deals 3")
		assert_eq(
			int(engine.state.card_instances[str(ally)].get("power", 0)),
			2 if command_value == 1 else 1,
			"optional Command buff power",
		)
		assert_eq(
			int(engine.state.card_instances[str(ally)].get("toughness", 0)),
			2 if command_value == 1 else 1,
			"optional Command buff toughness",
		)
		assert_eq(
			DerivedState.get_player_counter(engine.state.get_player(0), "command"),
			0,
			"Command spent when paid (or none was available)",
		)
	# Quiet Knock: optional 1 Leverage to pin the attacking opposing unit.
	for leverage_value in [0, 1]:
		var engine2 = Fixture._new_engine(dev, {"p1_faction": "underworld", "p2_faction": "military"})
		assert_true(Fixture._start_to_development(engine2), "quiet knock probe reaches development")
		Fixture._give_resources(engine2, 0, "underworld")
		var knock := Fixture._give_card_to_hand(engine2, 0, Fixture._card_runtime(dev, "und_o_quiet_knock"))
		var set_action := Fixture._find_legal_card_action(engine2, "set_operation", knock)
		assert_false(set_action.is_empty(), "Quiet Knock can be set")
		assert_true(bool(Fixture._submit_legal(engine2, set_action).get("ok", false)), "Quiet Knock set")
		_set_counter(engine2, 0, "leverage", leverage_value)
		# Advance P0 through Development/Combat/End to P1's Development phase.
		for _i in range(8):
			if int(engine2.state.active_seat) == 1 and int(engine2.state.phase) == GameState.Phase.DEVELOPMENT:
				break
			var actor := int(engine2.state.active_seat)
			assert_true(bool(Fixture._act(engine2, actor, "end_phase").get("ok", false)), "advance phase")
		var attacker := Fixture._spawn_on_battlefield(
			engine2, 1, Fixture._unit_runtime("quiet_knock_attacker", "military", 2, 2), true, false
		)
		assert_true(bool(Fixture._act(engine2, 1, "end_phase").get("ok", false)), "P1 reaches Combat")
		assert_true(
			bool(
				(
					Fixture
					. _act(
						engine2,
						1,
						"declare_attackers",
						{"attackers": [{"instance_id": attacker, "target_seat": 0}]},
					)
					. get("ok", false)
				)
			),
			"P1 declares an attack",
		)
		_drain_all(engine2, {"pay": true})
		var pinned := DerivedState.has_status(engine2.state.card_instances[str(attacker)], DerivedState.STATUS_PINNED)
		assert_eq(pinned, leverage_value >= 1, "Quiet Knock pin matches Leverage payment")
		assert_eq(
			DerivedState.get_player_counter(engine2.state.get_player(0), "leverage"),
			0 if leverage_value >= 1 else leverage_value,
			"1 Leverage spent to pin",
		)


func test_attack_trigger_optional_decision_resumes_deferred_combat() -> void:
	# Regression: an optional attack trigger decision (Warrant 1 on Pound Warden,
	# or any AST may during the attack-trigger window) must resume the parked
	# combat blockers step after the decision is answered, not re-offer
	# declare_attackers (COMBAT_ALREADY_DECLARED).
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "government", "p2_faction": "military"})
	assert_true(Fixture._start_to_development(engine), "warrant combat probe reaches development")
	var attacker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "gov_u_pound_warden"), true, false
	)
	var target := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("warrant_target", "military", 0, 2), true, false
	)
	assert_true(Fixture._advance_to_combat(engine), "probe reaches combat")
	var attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	assert_true(bool(attack.get("ok", false)), "Pound Warden attacks")
	_drain_all(engine, {"confirm": true})
	assert_true(
		DerivedState.has_status(engine.state.card_instances[str(target)], DerivedState.STATUS_PINNED),
		"Warrant 1 pinned the legal target after answering the optional prompt",
	)
	var pending: Dictionary = engine.state.pending_decision
	assert_eq(str(pending.get("type", "")), "combat", "combat window resumed after decision")
	assert_eq(str(pending.get("step", "")), "blocks", "blockers step is active after trigger decision")
	var legal_types: Array = []
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if raw_action is Dictionary:
			legal_types.append(str((raw_action as Dictionary).get("type", "")))
	assert_true(legal_types.has("skip_blocks") or legal_types.has("assign_blockers"), "block step actions open")
	assert_false(legal_types.has("declare_attackers"), "declare_attackers is not re-offered")


func test_crane_overseer_exert_payoff_and_reprisal_text() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	assert_true(Fixture._start_to_development(engine), "crane overseer probe reaches development")
	var crane := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "ind_u_crane_overseer"), true, false
	)
	var worker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._card_runtime(dev, "ind_u_boiler_tender"), true, false
	)
	var target := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("boiler_target", "government", 1, 2), true, false
	)
	var ping := Fixture._find_legal_ability(engine, worker)
	assert_false(ping.is_empty(), "Boiler Tender Exert ping legal on ready unit")
	assert_true(bool(Fixture._submit_legal(engine, ping).get("ok", false)), "Boiler Tender exerts")
	_drain_all(engine)
	assert_eq(int(engine.state.card_instances[str(target)].get("damage", 0)), 1, "1 damage dealt")
	assert_eq(
		DerivedState.get_card_counter(engine.state.card_instances[str(crane)], "+1/+1"),
		1,
		"Crane Overseer triggers on controller's exert once per turn",
	)
	# Reprisal-style attacked triggers: Ward Constable taxes attacker and gains Ward.
	var reprisal = Fixture._new_engine(dev, {"p1_faction": "government", "p2_faction": "military"})
	assert_true(Fixture._start_to_development(reprisal), "reprisal probe reaches development")
	var constable := Fixture._spawn_on_battlefield(
		reprisal, 0, Fixture._card_runtime(dev, "gov_u_ward_constable"), true, false
	)
	var attacker := Fixture._spawn_on_battlefield(
		reprisal, 1, Fixture._unit_runtime("reprisal_attacker", "military", 1, 1), true, false
	)
	for _i in range(12):
		if int(reprisal.state.active_seat) == 1 and int(reprisal.state.phase) == GameState.Phase.DEVELOPMENT:
			break
		var actor := int(reprisal.state.active_seat)
		assert_true(
			bool(Fixture._act(reprisal, actor, "end_phase").get("ok", false)),
			"advance to P1 development (step %d)" % _i,
		)
	assert_eq(int(reprisal.state.active_seat), 1, "P1 is active")
	assert_eq(int(reprisal.state.phase), GameState.Phase.DEVELOPMENT, "P1 is in Development")
	assert_true(bool(Fixture._act(reprisal, 1, "end_phase").get("ok", false)), "P1 enters Combat")
	assert_true(
		bool(
			(
				Fixture
				. _act(
					reprisal,
					1,
					"declare_attackers",
					{"attackers": [{"instance_id": attacker, "target_seat": 0}]},
				)
				. get("ok", false)
			)
		),
		"P1 attacks",
	)
	_drain_all(reprisal)
	assert_eq(DerivedState.get_player_counter(reprisal.state.get_player(1), "debt"), 1, "attacker gains Debt")
	assert_eq(DerivedState.get_player_counter(reprisal.state.get_player(0), "ward"), 0, "defender gains no Ward")
	assert_true(
		(reprisal.state.get_player(0)["zones"]["battlefield"] as Array).has(constable),
		"Ward Constable stays on battlefield",
	)
