extends "res://tests/framework/test_case.gd"
## Focused deterministic coverage for the 2026-12-28 reset Leader/Doctrine
## baseline (docs/design-reset/faction-identities-and-leaders-doctrines.md):
## passive/triggered defaults, targeted triggered abilities, conditional static
## attack auras, optional sacrifice costs, and rare activated sinks.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")


func _leader_engine(dev: Dictionary, faction: String, leader_id: String):
	var runtime := Fixture._leader_runtime(dev, leader_id)
	var engine := (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": faction,
				"p1_leader": runtime,
				"p1_deck": Fixture._filler_deck(faction, 10),
			},
		)
	)
	assert_true(Fixture._start_to_development(engine), "%s probe reaches development" % leader_id)
	Fixture._give_resources(engine, 0, faction)
	var deploy := Fixture._legal_actions_of(engine, "deploy_leader")
	assert_false(deploy.is_empty(), "%s deploy legal" % leader_id)
	assert_true(bool(Fixture._submit_legal(engine, deploy[0]).get("ok", false)), "%s deploys" % leader_id)
	Fixture._drain_pending(engine)
	return engine


func _resolve_triggers(engine) -> void:
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	Fixture._drain_pending(engine)


func _add_debt(engine, actor: int, seat: int, amount: int = 1) -> void:
	var events: Array = []
	DebtHook.add_debt(engine, actor, seat, amount, events, {"cause": "effect", "reason": "test"})
	_resolve_triggers(engine)


func _pay_debt(engine, actor: int, seat: int, amount: int = 1) -> void:
	var events: Array = []
	DebtHook.pay_debt_card(engine, actor, seat, amount, events, {"cause": "effect", "reason": "test"})
	_resolve_triggers(engine)


func _next_own_turn(engine, seat: int = 0) -> bool:
	var start_turn := int(engine.state.turn_number)
	for _i in range(24):
		if (
			int(engine.state.active_seat) == seat
			and int(engine.state.phase) == GameState.Phase.DEVELOPMENT
			and int(engine.state.turn_number) > start_turn
		):
			return true
		var active := int(engine.state.active_seat)
		if not bool(Fixture._act(engine, active, "end_phase").get("ok", false)):
			return false
	return false


func _friendly_counter_total(engine, player: Dictionary, counter_id: String) -> int:
	var total := 0
	for raw_iid in player.get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
		total += DerivedState.get_card_counter(card, counter_id)
	return total


func _flagged_cannot_be_blocked_count(engine, player: Dictionary) -> int:
	var total := 0
	for raw_iid in player.get("zones", {}).get("battlefield", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_iid)), {})
		if bool(DerivedState.capabilities(card, 0).get("cannot_be_blocked", false)):
			total += 1
	return total


func _grant_capability_effect_count(engine) -> int:
	var total := 0
	for raw_effect in engine.state.temporary_effects:
		if raw_effect is Dictionary and str((raw_effect as Dictionary).get("type", "")) == "grant_capability":
			total += 1
	return total


func test_magistrate_aldous_debt_paid_grants_ward_once_per_turn() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "government", "gov_l_magistrate_aldous")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Aldous has no activated ability")
	# The owner's own Debt payment does not trigger the Leader.
	_add_debt(engine, 1, 0)
	_pay_debt(engine, 0, 0)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 0, "self Debt payment grants no Ward")
	# Another player's first Debt payment this turn grants 1 Ward.
	_add_debt(engine, 0, 1)
	_pay_debt(engine, 1, 1)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "another player paying Debt grants 1 Ward")
	# Second other-player payment same turn is capped.
	_add_debt(engine, 0, 1)
	_pay_debt(engine, 1, 1)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "second payment same turn adds no Ward")
	# Next own turn resets the once-per-turn trigger (Ward expires at Start S6).
	assert_true(_next_own_turn(engine), "advance to next own turn")
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 0, "Ward expired at Start S6")
	_add_debt(engine, 0, 1)
	_pay_debt(engine, 1, 1)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "next turn Debt payment grants Ward again")


func test_master_of_works_retains_process_citizen_and_exert_pin() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "government", "gov_l_master_of_works")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 0, "no Citizen before processing")
	var process_actions := Fixture._legal_actions_of(engine, "process_card")
	assert_false(process_actions.is_empty(), "a Unit can be processed")
	assert_true(bool(Fixture._submit_legal(engine, process_actions[0]).get("ok", false)), "processing resolves")
	_resolve_triggers(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "processing creates a Citizen")
	var enemy := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("master_works_target", "military", 2, 2), true, false
	)
	Fixture._force_ready(engine, leader_iid)
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Master of Works Exert pin is legal")
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Condemn the Site resolves")
	_resolve_triggers(engine)
	assert_true(
		DerivedState.has_status(engine.state.card_instances[str(enemy)], DerivedState.STATUS_PINNED),
		"Master of Works pins target opposing unit",
	)
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "once-per-turn Exert pin is used up")


func test_marshal_vane_conditional_attacking_aura_and_block_debuff() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "military", "mil_l_marshal_vane")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("vane_solo_ally", "military", 2, 2), true, false
	)
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Vane has no activated ability")
	Fixture._force_ready(engine, leader_iid)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 2, "lone ally has no attack aura")
	assert_true(Fixture._advance_to_combat(engine), "Vane probe reaches combat")
	var solo_attack := Fixture._act(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": ally, "target_seat": 1}]}
	)
	assert_true(bool(solo_attack.get("ok", false)), "lone ally attacks")
	Fixture._drain_pending(engine)
	assert_eq(
		int(engine.state.card_instances[str(ally)].get("power", 0)),
		2,
		"one attacker does not enable Field Logistics",
	)
	# Two attackers (including the Leader itself) receive the +1/+0 aura.
	var duo_engine = _leader_engine(dev, "military", "mil_l_marshal_vane")
	var duo_p1: Dictionary = duo_engine.state.get_player(0)
	var duo_leader := int(duo_p1["leader"]["instance_id"])
	var duo_ally := Fixture._spawn_on_battlefield(
		duo_engine, 0, Fixture._unit_runtime("vane_duo_ally", "military", 2, 2), true, false
	)
	var bystander := Fixture._spawn_on_battlefield(
		duo_engine, 0, Fixture._unit_runtime("vane_bystander", "military", 2, 2), true, false
	)
	Fixture._force_ready(duo_engine, duo_leader)
	assert_true(Fixture._advance_to_combat(duo_engine), "duo probe reaches combat")
	var duo_attack := (
		Fixture
		. _act(
			duo_engine,
			0,
			"declare_attackers",
			{
				"attackers":
				[
					{"instance_id": duo_leader, "target_seat": 1},
					{"instance_id": duo_ally, "target_seat": 1},
				]
			},
		)
	)
	assert_true(bool(duo_attack.get("ok", false)), "Vane and ally attack together")
	Fixture._drain_pending(duo_engine)
	assert_eq(
		int(duo_engine.state.card_instances[str(duo_leader)].get("power", 0)),
		4,
		"attacking Vane counts as a unit and gets +1/+0",
	)
	assert_eq(
		int(duo_engine.state.card_instances[str(duo_ally)].get("power", 0)),
		3,
		"attacking ally gets +1/+0 while two units attack",
	)
	assert_eq(
		int(duo_engine.state.card_instances[str(bystander)].get("power", 0)),
		2,
		"non-attacking friendly unit does not get the attack aura",
	)
	assert_true(bool(Fixture._act(duo_engine, 1, "skip_blocks", {}).get("ok", false)), "defender skips blocks")
	assert_true(bool(Fixture._act(duo_engine, 0, "resolve_combat", {}).get("ok", false)), "combat resolves")
	Fixture._drain_pending(duo_engine)
	assert_eq(
		int(duo_engine.state.card_instances[str(duo_leader)].get("power", 0)),
		3,
		"attacking aura expires after combat",
	)
	assert_eq(
		int(duo_engine.state.card_instances[str(duo_ally)].get("power", 0)),
		2,
		"attacking ally returns to base power after combat",
	)
	# Block trigger retains the Vigil-style -1 power debuff.
	var block_engine = (
		Fixture
		. _new_engine(
			dev,
			{"p1_faction": "military", "first_player_seat": 1, "p1_deck": Fixture._filler_deck("military", 8)},
		)
	)
	assert_true(Fixture._start_to_development(block_engine), "block probe reaches development")
	var vane_runtime := Fixture._leader_runtime(dev, "mil_l_marshal_vane")
	var blocker := Fixture._spawn_on_battlefield(block_engine, 0, vane_runtime, true, false)
	var attacker := Fixture._spawn_on_battlefield(
		block_engine, 1, Fixture._unit_runtime("vane_block_attacker", "military", 3, 3), true, false
	)
	assert_true(Fixture._advance_to_combat(block_engine), "block probe reaches P2 combat")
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
	assert_true(bool(block.get("ok", false)), "Vane blocks")
	Fixture._drain_pending(block_engine)
	assert_eq(
		int(block_engine.state.card_instances[str(attacker)].get("power", 0)),
		2,
		"Hold the Line gives the blocked attacker -1 power",
	)


func test_intendant_harrow_command_spend_grants_cannot_be_blocked_once_per_turn() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "military", "mil_l_intendant_harrow")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Harrow has no activated ability")
	var process_actions := Fixture._legal_actions_of(engine, "process_card")
	assert_false(process_actions.is_empty(), "a Unit can be processed")
	assert_true(bool(Fixture._submit_legal(engine, process_actions[0]).get("ok", false)), "processing resolves")
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 1, "processing gains 1 Command")
	Fixture._spawn_on_battlefield(engine, 0, Fixture._unit_runtime("harrow_striker", "military", 2, 2), true, false)
	var relay := Fixture._spawn_on_battlefield(engine, 0, Fixture._card_runtime(dev, "mil_i_signal_relay"), true, false)
	DerivedState.set_player_counter(p1, "command", 2)
	var relay_action := Fixture._find_legal_ability(engine, relay)
	assert_false(relay_action.is_empty(), "Signal Relay is legal with 2 Command")
	assert_true(bool(Fixture._submit_legal(engine, relay_action).get("ok", false)), "Signal Relay spends Command")
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 1, "1 Command spent by Signal Relay")
	assert_eq(_flagged_cannot_be_blocked_count(engine, p1), 1, "Harrow grants one friendly unit cannot_be_blocked")
	var granted_card: Dictionary = {}
	for raw_iid in p1["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if bool(DerivedState.capabilities(card, 0).get("cannot_be_blocked", false)):
			granted_card = card
			break
	assert_false(granted_card.is_empty(), "a friendly unit holds the grant")
	assert_true(
		str(granted_card.get("card_id", "")) in ["mil_l_intendant_harrow", "harrow_striker"],
		"grant targets a friendly unit",
	)
	assert_eq(_grant_capability_effect_count(engine), 1, "one temporary grant recorded")
	# A second Command spend in the same turn does not trigger again.
	DerivedState.set_player_counter(p1, "command", 2)
	var spend_events: Array = []
	PlayerCounters.spend_counter(engine, 0, p1, "command", 2, spend_events)
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 0, "second Command spend resolves")
	assert_eq(_grant_capability_effect_count(engine), 1, "second Command spend same turn creates no extra grant")
	# Non-cost Command removal (reason effect) does not trigger Harrow.
	var fresh = _leader_engine(dev, "military", "mil_l_intendant_harrow")
	var fresh_p1: Dictionary = fresh.state.get_player(0)
	DerivedState.set_player_counter(fresh_p1, "command", 2)
	var remove_events: Array = []
	DerivedState.remove_player_counter(fresh, fresh_p1, "command", 1, remove_events, {"seat": 0, "reason": "effect"})
	_resolve_triggers(fresh)
	assert_eq(DerivedState.get_player_counter(fresh_p1, "command"), 1, "non-cost Command removal still removes")
	assert_eq(_grant_capability_effect_count(fresh), 0, "non-cost Command removal does not trigger Harrow")


func test_guildmaster_orla_vey_sacrifice_puts_counter_on_friendly_unit() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "commerce", "com_l_guildmaster_orla_vey")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Orla has no activated ability")
	var ally1 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("orla_sacrifice_1", "commerce", 1, 1), true, false
	)
	var ally2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("orla_sacrifice_2", "commerce", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(ally1)].get("power", 0)), 1, "Orla has no static power aura")
	assert_eq(int(engine.state.card_instances[str(ally1)].get("toughness", 0)), 1, "Orla has no static toughness aura")
	var sacrifice_events: Array = []
	Checkpoint.sacrifice_permanent(engine, p1, ally1, sacrifice_events, "test")
	_resolve_triggers(engine)
	assert_eq(_friendly_counter_total(engine, p1, "+1/+1"), 1, "first friendly sacrifice puts one +1/+1 counter")
	var found_counter := false
	for raw_iid in p1["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if DerivedState.get_card_counter(card, "+1/+1") == 1:
			found_counter = true
			assert_eq(int(card.get("power", 0)), int(card.get("base_power", 0)) + 1, "counter raises power")
			assert_eq(int(card.get("toughness", 0)), int(card.get("base_toughness", 0)) + 1, "counter raises toughness")
	assert_true(found_counter, "counter is on a friendly unit")
	var sacrifice_events2: Array = []
	Checkpoint.sacrifice_permanent(engine, p1, ally2, sacrifice_events2, "test")
	_resolve_triggers(engine)
	assert_eq(_friendly_counter_total(engine, p1, "+1/+1"), 1, "second friendly sacrifice same turn adds no counter")
	# Opponent sacrifices do not trigger Orla and do not consume the limit.
	var other_engine = _leader_engine(dev, "commerce", "com_l_guildmaster_orla_vey")
	var other_p1: Dictionary = other_engine.state.get_player(0)
	var other_p2: Dictionary = other_engine.state.get_player(1)
	var opp_unit := Fixture._spawn_on_battlefield(
		other_engine, 1, Fixture._unit_runtime("orla_opp_sacrifice", "military", 1, 1), true, false
	)
	var opp_events: Array = []
	Checkpoint.sacrifice_permanent(other_engine, other_p2, opp_unit, opp_events, "test")
	_resolve_triggers(other_engine)
	assert_eq(_friendly_counter_total(other_engine, other_p1, "+1/+1"), 0, "opponent sacrifice does not trigger Orla")
	var own_unit := Fixture._spawn_on_battlefield(
		other_engine, 0, Fixture._unit_runtime("orla_own_sacrifice", "commerce", 1, 1), true, false
	)
	var own_events: Array = []
	Checkpoint.sacrifice_permanent(other_engine, other_p1, own_unit, own_events, "test")
	_resolve_triggers(other_engine)
	assert_eq(
		_friendly_counter_total(other_engine, other_p1, "+1/+1"),
		1,
		"owner sacrifice still triggers after opponent sacrifice",
	)


func test_bailiff_sera_quill_debt_paid_life_loss_once_per_turn() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "commerce", "com_l_sera_quill")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Sera has no activated ability")
	_add_debt(engine, 0, 1)
	_pay_debt(engine, 1, 1)
	assert_eq(int(p2["life"]), 23, "another player paying Debt loses 1 life")
	_add_debt(engine, 0, 1)
	_pay_debt(engine, 1, 1)
	assert_eq(int(p2["life"]), 23, "second payment same turn causes no extra life loss")
	_add_debt(engine, 1, 0)
	_pay_debt(engine, 0, 0)
	assert_eq(int(p1["life"]), 24, "owner paying own Debt does not trigger Sera")
	assert_true(_next_own_turn(engine), "advance to next own turn")
	_add_debt(engine, 0, 1)
	_pay_debt(engine, 1, 1)
	assert_eq(int(p2["life"]), 22, "next turn Debt payment causes life loss again")


func test_foreman_kessler_counter_aura_and_first_counter_trigger() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "industry", "ind_l_foreman_kessler")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Kessler has no activated ability")
	var first := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("kessler_first", "industry", 1, 1), true, false
	)
	var second := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("kessler_second", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(first)].get("power", 0)), 1, "no counter -> no power aura")
	assert_eq(int(engine.state.card_instances[str(first)].get("toughness", 0)), 1, "no counter -> no toughness aura")
	var add_events: Array = []
	(
		EffectExecutor
		. apply_effects(
			engine,
			0,
			[{"op": "add_counter", "counter": "+1/+1", "amount": 1}],
			{},
			add_events,
			[{"instance_id": first}],
			{},
		)
	)
	_resolve_triggers(engine)
	var first_card: Dictionary = engine.state.card_instances[str(first)]
	assert_eq(int(first_card.get("power", 0)), 3, "first counter placement grants +1/+0 and counter +1 power")
	assert_eq(int(first_card.get("toughness", 0)), 3, "counter + static +0/+1 aura")
	var add_events2: Array = []
	(
		EffectExecutor
		. apply_effects(
			engine,
			0,
			[{"op": "add_counter", "counter": "+1/+1", "amount": 1}],
			{},
			add_events2,
			[{"instance_id": second}],
			{},
		)
	)
	_resolve_triggers(engine)
	assert_eq(
		int(engine.state.card_instances[str(second)].get("power", 0)),
		2,
		"second counter placement same turn gets no +1/+0 trigger",
	)
	assert_eq(
		int(engine.state.card_instances[str(second)].get("toughness", 0)), 3, "static aura applies to counter holder"
	)
	# Opponent counters do not trigger the owner's Leader or apply the friendly aura.
	var opp_engine = _leader_engine(dev, "industry", "ind_l_foreman_kessler")
	var opp_friendly := Fixture._spawn_on_battlefield(
		opp_engine, 0, Fixture._unit_runtime("kessler_friendly", "industry", 1, 1), true, false
	)
	var opp_unit := Fixture._spawn_on_battlefield(
		opp_engine, 1, Fixture._unit_runtime("kessler_opponent", "military", 1, 1), true, false
	)
	var opp_events: Array = []
	(
		EffectExecutor
		. apply_effects(
			opp_engine,
			1,
			[{"op": "add_counter", "counter": "+1/+1", "amount": 1}],
			{},
			opp_events,
			[{"instance_id": opp_unit}],
			{},
		)
	)
	_resolve_triggers(opp_engine)
	assert_eq(int(opp_engine.state.card_instances[str(opp_unit)].get("power", 0)), 2, "opponent counter only")
	assert_eq(int(opp_engine.state.card_instances[str(opp_unit)].get("toughness", 0)), 2, "aura is friendly-only")
	assert_eq(int(opp_engine.state.card_instances[str(opp_friendly)].get("power", 0)), 1, "friendly untouched")
	var own_events: Array = []
	(
		EffectExecutor
		. apply_effects(
			opp_engine,
			0,
			[{"op": "add_counter", "counter": "+1/+1", "amount": 1}],
			{},
			own_events,
			[{"instance_id": opp_friendly}],
			{},
		)
	)
	_resolve_triggers(opp_engine)
	assert_eq(
		int(opp_engine.state.card_instances[str(opp_friendly)].get("power", 0)),
		3,
		"owner counter trigger still available after opponent counter",
	)


func test_director_maren_holt_process_and_first_exert_tokens() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "industry", "ind_l_director_maren_holt")
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Maren Holt has no activated ability")
	var process_actions := Fixture._legal_actions_of(engine, "process_card")
	assert_false(process_actions.is_empty(), "a Unit can be processed")
	assert_true(bool(Fixture._submit_legal(engine, process_actions[0]).get("ok", false)), "processing resolves")
	_resolve_triggers(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 1, "processing creates a Citizen")
	var worker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("maren_worker", "industry", 1, 1), true, false
	)
	var exert_events: Array = []
	assert_true(
		bool(
			(
				CostManager
				. pay(
					engine,
					0,
					[{"type": "commit", "target": "self"}],
					{},
					exert_events,
					{"source_instance_id": worker},
				)
				. get("ok", false)
			)
		),
		"first friendly unit exerts",
	)
	_resolve_triggers(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 2, "first exert creates a Citizen")
	var worker2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("maren_worker_2", "industry", 1, 1), true, false
	)
	var exert_events2: Array = []
	assert_true(
		bool(
			(
				CostManager
				. pay(
					engine,
					0,
					[{"type": "commit", "target": "self"}],
					{},
					exert_events2,
					{"source_instance_id": worker2},
				)
				. get("ok", false)
			)
		),
		"second friendly unit exerts",
	)
	_resolve_triggers(engine)
	assert_eq(Fixture._count_battlefield_cards(engine, 0, "citizen_token"), 2, "second exert same turn no Citizen")


func test_broker_vex_spend_two_leverage_life_loss_and_lethal_reach() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "underworld", "und_l_broker_vex")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Vex activation needs 2 Leverage")
	DerivedState.set_player_counter(p2, "ward", 3)
	DerivedState.add_player_counter(engine, p1, "leverage", 2, [], {"seat": 0, "reason": "test"})
	var ability := Fixture._find_legal_ability(engine, leader_iid)
	assert_false(ability.is_empty(), "Vex activation legal with 2 Leverage")
	assert_true(bool(Fixture._submit_legal(engine, ability).get("ok", false)), "Vex activation resolves")
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "2 Leverage spent")
	assert_eq(int(p2["life"]), 22, "target opponent loses 2 life")
	assert_eq(DerivedState.get_player_counter(p2, "ward"), 3, "Ward does not absorb lose_life")
	# Lethal reach and once-per-turn limit through a fresh engine with 2 life opponent.
	var lethal_engine = _leader_engine(dev, "underworld", "und_l_broker_vex")
	var lethal_p1: Dictionary = lethal_engine.state.get_player(0)
	var lethal_p2: Dictionary = lethal_engine.state.get_player(1)
	lethal_p2["life"] = 2
	DerivedState.add_player_counter(lethal_engine, lethal_p1, "leverage", 2, [], {"seat": 0, "reason": "test"})
	var lethal_action := Fixture._find_legal_ability(lethal_engine, int(lethal_p1["leader"]["instance_id"]))
	assert_false(lethal_action.is_empty(), "lethal Vex activation legal")
	assert_true(bool(Fixture._submit_legal(lethal_engine, lethal_action).get("ok", false)), "lethal Vex resolves")
	_resolve_triggers(lethal_engine)
	assert_true(lethal_engine.state.game_over, "2 life loss eliminates opponent")
	assert_true(
		(
			int(lethal_engine.state.get_player(1).get("status", GameState.PlayerStatus.ALIVE))
			!= GameState.PlayerStatus.ALIVE
		),
		"opponent is eliminated by Vex reach",
	)


func test_dockboss_sable_token_aura_and_token_death_triggers() -> void:
	var dev := Fixture._load_dev()
	var engine = _leader_engine(dev, "underworld", "und_l_dockboss_sable")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var leader_iid := int(p1["leader"]["instance_id"])
	assert_true(Fixture._find_legal_ability(engine, leader_iid).is_empty(), "Sable has no activated ability")
	var token_events: Array = []
	(
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{"op": "create_token", "token": "citizen_token", "count": 2, "controller": "controller"},
			{},
			token_events,
			{"source_instance_id": leader_iid},
		)
	)
	var opp_token_events: Array = []
	(
		EffectExecutor
		. apply_effect(
			engine,
			1,
			{"op": "create_token", "token": "citizen_token", "count": 1, "controller": "controller"},
			{},
			opp_token_events,
			{},
		)
	)
	var non_token := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("sable_non_token", "underworld", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	var friendly_tokens: Array = []
	for raw_iid in p1["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances[str(int(raw_iid))]
		if str(card.get("card_id", "")) == "citizen_token":
			friendly_tokens.append(int(raw_iid))
	var opp_tokens: Array = []
	for raw_iid2 in p2["zones"]["battlefield"]:
		var card2: Dictionary = engine.state.card_instances[str(int(raw_iid2))]
		if str(card2.get("card_id", "")) == "citizen_token":
			opp_tokens.append(int(raw_iid2))
	assert_eq(friendly_tokens.size(), 2, "two friendly tokens")
	assert_eq(opp_tokens.size(), 1, "one opposing token")
	assert_eq(
		int(engine.state.card_instances[str(int(friendly_tokens[0]))].get("power", 0)),
		2,
		"friendly token gets +1/+0",
	)
	assert_eq(
		int(engine.state.card_instances[str(int(friendly_tokens[0]))].get("toughness", 0)),
		1,
		"friendly token toughness unchanged",
	)
	assert_eq(int(engine.state.card_instances[str(non_token)].get("power", 0)), 1, "non-token unaffected")
	assert_eq(
		int(engine.state.card_instances[str(int(opp_tokens[0]))].get("power", 0)),
		1,
		"opposing token unaffected",
	)
	Checkpoint.destroy_nonleader(engine, p1, non_token, [], "test")
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "non-token death gives no Leverage")
	Checkpoint.destroy_nonleader(engine, p2, int(opp_tokens[0]), [], "test")
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0, "opposing token death gives no Leverage")
	Checkpoint.destroy_nonleader(engine, p1, int(friendly_tokens[0]), [], "test")
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 1, "first friendly token death gives 1 Leverage")
	Checkpoint.destroy_nonleader(engine, p1, int(friendly_tokens[1]), [], "test")
	_resolve_triggers(engine)
	assert_eq(
		DerivedState.get_player_counter(p1, "leverage"), 1, "second friendly token death same turn gives no extra"
	)
