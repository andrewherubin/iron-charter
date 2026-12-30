extends "res://tests/framework/test_case.gd"
## Model B passive-first Doctrine framework tests: full runtime ability
## preservation, triggered persistent-source collection (including pre-collected
## trigger_entries events), queue-time once-per-turn limits, generic conditions,
## no activation action for passive-only Doctrines, optional activated support,
## elimination cleanup, APNAP ordering, and each revised alpha Doctrine.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _set_player_counter(engine, seat: int, counter: String, value: int) -> void:
	DerivedState.set_player_counter(engine.state.get_player(seat), counter, value)


func _resolve_triggers(engine) -> void:
	var events: Array = []
	engine._resolve_pending_triggers(events)
	Fixture._drain_pending(engine)


func _add_player_counter(engine, seat: int, counter: String, amount: int) -> void:
	var events: Array = []
	DerivedState.add_player_counter(
		engine, engine.state.get_player(seat), counter, amount, events, {"seat": seat, "reason": "test"}
	)
	_resolve_triggers(engine)


func _gain_command(engine, seat: int = 0) -> void:
	_add_player_counter(engine, seat, "command", 1)


func _gain_leverage(engine, seat: int = 0) -> void:
	_add_player_counter(engine, seat, "leverage", 1)


func _run_effect(engine, actor: int, effects: Array, targets: Array = [], source: Dictionary = {}) -> void:
	var events: Array = []
	EffectExecutor.apply_effects(engine, actor, effects, source, events, targets, {})
	_resolve_triggers(engine)


func _make_tokens(engine, actor: int, token: String = "citizen_token", count: int = 1) -> void:
	_run_effect(engine, actor, [{"op": "create_token", "token": token, "count": count, "controller": "controller"}])


func _give_debt(engine, actor: int, target_seat: int, amount: int = 1) -> void:
	var events: Array = []
	DebtHook.add_debt(engine, actor, target_seat, amount, events, {"cause": "effect", "reason": "test"})
	_resolve_triggers(engine)


func _give_plus_one(engine, actor: int, iid: int, amount: int = 1) -> void:
	_run_effect(engine, actor, [{"op": "add_counter", "counter": "+1/+1", "amount": amount}], [{"instance_id": iid}])


func _exert_card(engine, iid: int, seat: int = 0) -> void:
	var events: Array = []
	var card: Dictionary = engine.state.card_instances[str(iid)]
	ZoneMover.commit_card(engine, card, events, {"reason": "exert", "actor_seat": seat, "source": iid})
	_resolve_triggers(engine)


func _destroy_card(engine, seat: int, iid: int) -> void:
	var events: Array = []
	Checkpoint.destroy_nonleader(engine, engine.state.get_player(seat), iid, events, "test")
	_resolve_triggers(engine)


func _pass_to_combat(engine, combat_seat: int) -> bool:
	for _i in range(24):
		if int(engine.state.active_seat) == combat_seat and int(engine.state.phase) == GameState.Phase.COMBAT:
			return true
		var active := int(engine.state.active_seat)
		if int(engine.state.phase) == GameState.Phase.DEVELOPMENT:
			# Skip development by ending phase twice (Development -> Combat -> End).
			if not bool(Fixture._act(engine, active, "end_phase").get("ok", false)):
				return false
			continue
		if not bool(Fixture._act(engine, active, "end_phase").get("ok", false)):
			return false
	return false


func _attack(engine, seat: int, attacker: int, target_seat: int) -> Dictionary:
	var result := (
		Fixture
		. _act(
			engine,
			seat,
			"declare_attackers",
			{"attackers": [{"instance_id": attacker, "target_seat": target_seat}]},
		)
	)
	Fixture._drain_pending(engine)
	return result


func _count_tokens(engine, seat: int, card_id: String) -> int:
	return Fixture._count_battlefield_cards(engine, seat, card_id)


func _doctrine_engine(dev: Dictionary, doctrine_id: String, faction: String):
	var runtime := Fixture._doctrine_runtime(dev, doctrine_id)
	return (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": faction,
				"p1_doctrine": runtime,
				"p1_doctrine_id": doctrine_id,
			},
		)
	)


func _has_legal(engine, action_type: String, actor: int = -1) -> bool:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == action_type:
			if actor < 0 or int((raw as Dictionary).get("actor", -1)) == actor:
				return true
	return false


func test_runtime_preserves_all_doctrine_abilities_without_activated_requirement() -> void:
	var dev := Fixture._load_dev()
	for raw in dev["doctrines"]:
		var doctrine: Dictionary = raw
		var runtime: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(doctrine)
		var source_abilities: Array = doctrine.get("abilities", [])
		assert_eq((runtime.get("abilities", []) as Array).size(), source_abilities.size(), str(doctrine["id"]))
		assert_eq(bool(runtime.get("has_activated_ability", true)), false, str(doctrine["id"]))
		assert_eq((runtime.get("effects", []) as Array).size(), 0, str(doctrine["id"]))
		var triggered_count := 0
		for ab in runtime.get("abilities", []):
			if ab is Dictionary and str((ab as Dictionary).get("kind", "")) == "triggered":
				triggered_count += 1
		assert_greater(triggered_count, 0, "%s preserves triggered abilities" % str(doctrine["id"]))
	var legacy_activated := {
		"id": "legacy_doc",
		"persistent_effect": {"effects": [{"op": "gain_life", "amount": 1}]},
		"activated_ability":
		{
			"kind": "activated",
			"name": "Act",
			"effects": [{"op": "gain_life", "amount": 1}],
			"timing": "development",
		},
	}
	var legacy_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(legacy_activated)
	assert_true(bool(legacy_rt.get("has_activated_ability", false)), "legacy activated Doctrine still supported")
	assert_eq((legacy_rt.get("abilities", []) as Array).size(), 2, "legacy static+activated preserved")


func test_passive_only_doctrine_has_no_activation_action_or_allowance_use() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "gov_d_civic_ledger", "government")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	assert_false(_has_legal(engine, "activate_doctrine"), "passive Doctrine offers no activation")
	var p1: Dictionary = engine.state.get_player(0)
	assert_false(bool(p1["turn"]["doctrine_activated"]), "allowance untouched")
	var hash_before: String = engine.state.state_hash()
	var rejected := Fixture._act(engine, 0, "activate_doctrine", {"payment": {}})
	assert_false(bool(rejected.get("ok", true)), "passive activation rejected")
	assert_eq(str(rejected.get("error", "")), "DOCTRINE_NOT_AVAILABLE")
	assert_eq(engine.state.state_hash(), hash_before, "rejection does not mutate state")
	assert_false(bool(p1["turn"]["doctrine_activated"]), "rejection does not consume allowance")
	var view: Dictionary = engine.get_player_view(0)
	var own_doc: Dictionary = view["you"]["doctrine"]
	assert_eq(bool(own_doc.get("has_activated_ability", true)), false)
	assert_greater((own_doc.get("abilities", []) as Array).size(), 0, "owner sees structured Doctrine abilities")
	var other_doc: Dictionary = view["players"][1]["doctrine"]
	assert_eq(str(other_doc.get("id", "")), "")
	assert_false(other_doc.has("effects"), "opponent internals stay redacted")


func test_optional_activated_doctrine_with_ability_array_still_works() -> void:
	var dev := Fixture._load_dev()
	var runtime := {
		"id": "synthetic_active_doctrine",
		"name": "Synthetic Active Doctrine",
		"faction": "industry",
		"cost": {"generic": 0, "pips": {"industry": 1}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"persistent_effects": [],
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Passive Ping",
				"trigger": "turn_started",
				"once_per_turn": true,
				"effects": [{"op": "gain_life", "amount": 1}],
			},
			{
				"kind": "activated",
				"name": "Active",
				"timing": "development",
				"once_per_turn": true,
				"cost": {"generic": 0, "pips": {"industry": 1}},
				"effects": [{"op": "gain_life", "amount": 1}],
			},
		],
		"timing": "development",
		"text": "Passive ping plus optional activated ability.",
		"has_activated_ability": true,
	}
	var engine = (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": "industry",
				"p1_doctrine": runtime,
				"p1_doctrine_id": "synthetic_active_doctrine",
			},
		)
	)
	assert_true(Fixture._start_to_development(engine), "reaches development")
	Fixture._give_resources(engine, 0, "industry")
	var action := Fixture._find_legal_doctrine(engine)
	assert_false(action.is_empty(), "activated Doctrine offers activate_doctrine")
	assert_true(bool(Fixture._submit_legal(engine, action).get("ok", false)), "activation succeeds")
	var p1: Dictionary = engine.state.get_player(0)
	assert_true(bool(p1["turn"]["doctrine_activated"]), "activation consumes shared allowance")
	assert_eq(int(p1["life"]), 26, "start trigger + activation each gained 1 life")


func test_civic_ledger_attack_trigger_once_per_turn_and_targets_attacker() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "gov_d_civic_ledger", "government")
	assert_true(Fixture._start_to_development(engine), "P1 reaches development")
	var attacker_a := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("atk_a", "military", 1, 1), true, false
	)
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	# Advance to P2 combat; first P2 attack on P1 triggers once.
	assert_true(_pass_to_combat(engine, 1), "P2 reaches combat")
	assert_true(bool(_attack(engine, 1, attacker_a, 0).get("ok", false)), "P2 attacks P1")
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "first attack grants 1 Ward")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 1, "attacking player gains 1 Debt")
	# Simulate a second attacked event in the same global turn: once-per-turn blocks it.
	var events: Array = []
	var trigger_context := {"attacker_seat": 1, "defending_seat": 0, "defending_player": 0, "subject": 0}
	TriggerSystem.trigger_event(engine, "attacked", [0], trigger_context, events)
	_resolve_triggers(engine)
	assert_eq(DerivedState.get_player_counter(p1, "ward"), 1, "second attack same turn does not add Ward")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 1, "second attack same turn does not add Debt")
	# P1's own attack does not trigger its own Civic Ledger.
	var own_engine = _doctrine_engine(dev, "gov_d_civic_ledger", "government")
	assert_true(Fixture._start_to_development(own_engine), "own-attack engine reaches development")
	var own_attacker := Fixture._spawn_on_battlefield(
		own_engine, 0, Fixture._unit_runtime("own_atk", "government", 1, 1), true, false
	)
	_set_player_counter(own_engine, 0, "command", 0)
	assert_true(_pass_to_combat(own_engine, 0), "P1 reaches combat")
	assert_true(bool(_attack(own_engine, 0, own_attacker, 1).get("ok", false)), "P1 attacks")
	assert_eq(DerivedState.get_player_counter(own_engine.state.get_player(0), "ward"), 0, "own attack no Ward")
	assert_eq(DerivedState.get_player_counter(own_engine.state.get_player(1), "debt"), 0, "own attack no Debt")


func test_schedule_of_fines_debt_given_triggers_life_loss_once_per_turn() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "gov_d_schedule_of_fines", "government")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	# Giving another player Debt triggers 1 life loss once per turn.
	_give_debt(engine, 0, 1, 1)
	assert_eq(int(p2["life"]), 23, "debt recipient loses 1 life")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 1)
	# Second Debt to the same/another player this turn is capped.
	_give_debt(engine, 0, 1, 1)
	assert_eq(int(p2["life"]), 23, "second Debt this turn does not lose life again")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 2)
	# Self-Debt never triggers "another player".
	_give_debt(engine, 0, 0, 1)
	assert_eq(int(p1["life"]), 24, "self-Debt does not trigger Schedule of Fines")
	# Opponent giving Debt does not trigger the Doctrine owner's ability.
	_give_debt(engine, 1, 0, 1)
	assert_eq(int(p1["life"]), 24, "opponent's Debt gift does not trigger")
	# Next global turn resets once-per-turn: trigger fires again (clear capped Debt first).
	_set_player_counter(engine, 1, "debt", 0)
	resource_reset_next_turn(engine)
	_give_debt(engine, 0, 1, 1)
	assert_eq(int(p2["life"]), 23, "next turn trigger is available again")


func resource_reset_next_turn(engine) -> void:
	# Finish current turn and pass an opponent turn back, stopping in next Development.
	for _i in range(16):
		if int(engine.state.active_seat) == 0 and int(engine.state.phase) == GameState.Phase.DEVELOPMENT:
			return
		var active := int(engine.state.active_seat)
		Fixture._act(engine, active, "end_phase")


func test_field_discipline_block_trigger_command_and_buff_before_damage() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "mil_d_field_discipline", "military")
	assert_true(Fixture._start_to_development(engine), "P1 reaches development")
	var blocker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("blocker", "military", 1, 3), true, false
	)
	var blocker2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("blocker2", "military", 1, 3), true, false
	)
	var attackers: Array = []
	for idx in range(2):
		attackers.append(
			Fixture._spawn_on_battlefield(
				engine, 1, Fixture._unit_runtime("atk_%d" % idx, "government", 2, 2), true, false
			)
		)
	assert_true(_pass_to_combat(engine, 1), "P2 reaches combat")
	var attack := (
		Fixture
		. _act(
			engine,
			1,
			"declare_attackers",
			{
				"attackers":
				[
					{"instance_id": int(attackers[0]), "target_seat": 0},
					{"instance_id": int(attackers[1]), "target_seat": 0},
				]
			},
		)
	)
	assert_true(bool(attack.get("ok", false)), "P2 declares two attackers")
	var block := (
		Fixture
		. _act(
			engine,
			0,
			"assign_blockers",
			{
				"assignments":
				[
					{"blocker_instance_id": blocker, "attacker_instance_id": int(attackers[0])},
					{"blocker_instance_id": blocker2, "attacker_instance_id": int(attackers[1])},
				]
			},
		)
	)
	assert_true(bool(block.get("ok", false)), "P1 blocks with two units")
	Fixture._drain_pending(engine)
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(DerivedState.get_player_counter(p1, "command"), 1, "first block gains 1 Command")
	var blocker_card: Dictionary = engine.state.card_instances[str(blocker)]
	assert_eq(int(blocker_card.get("power", 0)), 2, "first blocker gets +1 power")
	assert_eq(int(blocker_card.get("toughness", 0)), 3, "first blocker gets +0 toughness")
	var blocker2_card: Dictionary = engine.state.card_instances[str(blocker2)]
	assert_eq(int(blocker2_card.get("power", 0)), 1, "second blocker same turn gets no buff")
	assert_eq(int(blocker2_card.get("toughness", 0)), 3)


func test_officer_cadre_command_gain_creates_one_conscript() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "mil_d_officer_cadre", "military")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	_gain_command(engine, 0)
	assert_eq(_count_tokens(engine, 0, "conscript_token"), 1, "first Command gain creates Conscript")
	_gain_command(engine, 0)
	assert_eq(_count_tokens(engine, 0, "conscript_token"), 1, "second Command gain same turn does not trigger")
	# Opponent gaining Command does not create a Conscript for the owner.
	_gain_command(engine, 1)
	assert_eq(_count_tokens(engine, 0, "conscript_token"), 1)
	# Other counter types do not trigger.
	_add_player_counter(engine, 0, "leverage", 1)
	assert_eq(_count_tokens(engine, 0, "conscript_token"), 1)


func test_output_quota_token_creation_adds_one_citizen_without_recursion() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "ind_d_output_quota", "industry")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	_make_tokens(engine, 0, "citizen_token", 2)
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 3, "2 created + 1 additional Citizen")
	_make_tokens(engine, 0, "citizen_token", 1)
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 4, "second token batch same turn no extra")
	_make_tokens(engine, 1, "citizen_token", 1)
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 4, "opponent token creation does not trigger")
	assert_eq(_count_tokens(engine, 1, "citizen_token"), 1)


func test_artificer_guilds_exert_and_counter_triggers_chain_once() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "ind_d_artificer_guilds", "industry")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("guild_unit", "industry", 2, 2), true, false
	)
	var unit2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("guild_unit_2", "industry", 2, 2), true, false
	)
	_exert_card(engine, unit, 0)
	var card: Dictionary = engine.state.card_instances[str(unit)]
	assert_eq(DerivedState.get_card_counter(card, "+1/+1"), 2, "exert counter + counter payoff = 2 counters")
	assert_eq(int(card.get("power", 0)), 4, "counters derive stats")
	# Second exert same turn does not trigger either once-per-turn ability.
	_exert_card(engine, unit2, 0)
	var card2: Dictionary = engine.state.card_instances[str(unit2)]
	assert_eq(DerivedState.get_card_counter(card2, "+1/+1"), 0, "second exert no counter this turn")
	# Opponent putting a counter on their unit does not trigger our ability 2.
	var opp_unit := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("opp_unit", "military", 1, 1), true, false
	)
	_give_plus_one(engine, 1, opp_unit, 1)
	var opp_card: Dictionary = engine.state.card_instances[str(opp_unit)]
	assert_eq(DerivedState.get_card_counter(opp_card, "+1/+1"), 1, "opponent unit keeps only its own counter")


func test_vested_interests_optional_sacrifice_cost_pay_decline_and_owner_only() -> void:
	var dev := Fixture._load_dev()
	# Paying 1 Commerce creates a Citizen and spends the resource.
	var engine = _doctrine_engine(dev, "com_d_vested_interests", "commerce")
	assert_true(Fixture._start_to_development(engine), "Vested Interests probe reaches development")
	assert_true(Fixture._find_legal_doctrine(engine).is_empty(), "passive Vested Interests offers no activation")
	var p1: Dictionary = engine.state.get_player(0)
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("vested_sacrifice", "commerce", 1, 1), true, false
	)
	var sacrifice_events: Array = []
	Checkpoint.sacrifice_permanent(engine, p1, unit, sacrifice_events, "test")
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	var pay_decision: Dictionary = (
		engine.state.pending_decisions[0] if not engine.state.pending_decisions.is_empty() else {}
	)
	assert_eq(str(pay_decision.get("kind", "")), "pay_cost", "Vested Interests offers a pay_cost decision")
	Fixture._drain_pending(engine, {"pay": true})
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 1, "paying 1 Commerce creates one Citizen")
	assert_eq(
		int(p1.get("resources", {}).get("commerce", {}).get("available", -1)),
		0,
		"paying Vested Interests spends 1 Commerce",
	)
	# Second friendly sacrifice same turn does not trigger.
	var unit2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("vested_sacrifice_2", "commerce", 1, 1), true, false
	)
	var sacrifice_events2: Array = []
	Checkpoint.sacrifice_permanent(engine, p1, unit2, sacrifice_events2, "test")
	var resolve_events2: Array = []
	engine._resolve_pending_triggers(resolve_events2)
	Fixture._drain_pending(engine, {"pay": true})
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 1, "second sacrifice same turn creates no extra Citizen")
	assert_true(engine.state.pending_decisions.is_empty(), "second sacrifice same turn opens no cost decision")
	# Declining pays nothing and creates no token.
	var decline_engine = _doctrine_engine(dev, "com_d_vested_interests", "commerce")
	assert_true(Fixture._start_to_development(decline_engine), "Vested Interests decline probe reaches development")
	var decline_unit := Fixture._spawn_on_battlefield(
		decline_engine, 0, Fixture._unit_runtime("vested_decline", "commerce", 1, 1), true, false
	)
	var decline_events: Array = []
	Checkpoint.sacrifice_permanent(
		decline_engine, decline_engine.state.get_player(0), decline_unit, decline_events, "test"
	)
	var decline_resolve_events: Array = []
	decline_engine._resolve_pending_triggers(decline_resolve_events)
	Fixture._drain_pending(decline_engine, {"pay": false})
	assert_eq(_count_tokens(decline_engine, 0, "citizen_token"), 0, "declining creates no Citizen")
	assert_eq(
		int(decline_engine.state.get_player(0).get("resources", {}).get("commerce", {}).get("available", -1)),
		1,
		"declining keeps the Commerce resource",
	)
	# Opponent sacrifice does not trigger the owner's Doctrine and does not consume the limit.
	var owner_only_engine = _doctrine_engine(dev, "com_d_vested_interests", "commerce")
	assert_true(Fixture._start_to_development(owner_only_engine), "owner-only probe reaches development")
	var opponent_unit := Fixture._spawn_on_battlefield(
		owner_only_engine, 1, Fixture._unit_runtime("opp_sacrifice", "military", 1, 1), true, false
	)
	var opponent_events: Array = []
	Checkpoint.sacrifice_permanent(
		owner_only_engine, owner_only_engine.state.get_player(1), opponent_unit, opponent_events, "test"
	)
	var opponent_resolve_events: Array = []
	owner_only_engine._resolve_pending_triggers(opponent_resolve_events)
	assert_true(owner_only_engine.state.pending_decisions.is_empty(), "opponent sacrifice opens no owner cost decision")
	assert_eq(_count_tokens(owner_only_engine, 0, "citizen_token"), 0, "opponent sacrifice creates no owner Citizen")
	var owner_unit := Fixture._spawn_on_battlefield(
		owner_only_engine, 0, Fixture._unit_runtime("owner_sacrifice", "commerce", 1, 1), true, false
	)
	var owner_events: Array = []
	Checkpoint.sacrifice_permanent(
		owner_only_engine, owner_only_engine.state.get_player(0), owner_unit, owner_events, "test"
	)
	var owner_resolve_events: Array = []
	owner_only_engine._resolve_pending_triggers(owner_resolve_events)
	Fixture._drain_pending(owner_only_engine, {"pay": true})
	assert_eq(
		_count_tokens(owner_only_engine, 0, "citizen_token"),
		1,
		"owner sacrifice still triggers after an opponent sacrifice",
	)
	# Unaffordable optional cost auto-declines without a prompt or token.
	var broke_engine = _doctrine_engine(dev, "com_d_vested_interests", "commerce")
	assert_true(Fixture._start_to_development(broke_engine), "unaffordable probe reaches development")
	var broke_p1: Dictionary = broke_engine.state.get_player(0)
	broke_p1["resources"]["commerce"]["available"] = 0
	var broke_unit := Fixture._spawn_on_battlefield(
		broke_engine, 0, Fixture._unit_runtime("vested_broke", "commerce", 1, 1), true, false
	)
	var broke_events: Array = []
	Checkpoint.sacrifice_permanent(broke_engine, broke_p1, broke_unit, broke_events, "test")
	var broke_resolve_events: Array = []
	broke_engine._resolve_pending_triggers(broke_resolve_events)
	assert_true(broke_engine.state.pending_decisions.is_empty(), "unaffordable Vested Interests opens no decision")
	assert_eq(_count_tokens(broke_engine, 0, "citizen_token"), 0, "unaffordable Vested Interests creates no Citizen")


func test_compound_ledger_attack_against_indebted_player() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "com_d_compound_ledger", "commerce")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var attacker := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("ledger_attacker", "commerce", 2, 2), true, false
	)
	var attacker2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("ledger_attacker_2", "commerce", 2, 2), true, false
	)
	var p2: Dictionary = engine.state.get_player(1)
	_set_player_counter(engine, 1, "debt", 2)
	assert_true(_pass_to_combat(engine, 0), "P1 reaches combat")
	# Attack with non-qualifying defender state bypass? One defender only; first attack triggers.
	assert_true(bool(_attack(engine, 0, attacker, 1).get("ok", false)), "first attack")
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 2, "defender at Debt cap 2 stays at 2 (overflow ignored)")
	assert_eq(int(p2["life"]), 23, "defender loses 1 life")
	# Second attacker same turn does not trigger again.
	# Need new combat? Cannot declare attackers twice; use direct unit_attacks event to test cap.
	var events: Array = []
	(
		TriggerSystem
		. trigger_event(
			engine,
			"unit_attacks",
			[0],
			{
				"attacker_seat": 0,
				"defending_seat": 1,
				"defending_player": 1,
				"subject": attacker2,
				"instance_id": attacker2,
			},
			events
		)
	)
	_resolve_triggers(engine)
	assert_eq(int(p2["life"]), 23, "second qualifying attack same turn does not trigger")
	# Debt at 2 threshold boundary: separate engine with defender at 1 Debt no trigger and limit not consumed.
	var engine2 = _doctrine_engine(dev, "com_d_compound_ledger", "commerce")
	assert_true(Fixture._start_to_development(engine2), "second engine reaches development")
	var atk2 := Fixture._spawn_on_battlefield(
		engine2, 0, Fixture._unit_runtime("ledger_atk", "commerce", 2, 2), true, false
	)
	_set_player_counter(engine2, 1, "debt", 1)
	assert_true(_pass_to_combat(engine2, 0), "second engine reaches combat")
	assert_true(bool(_attack(engine2, 0, atk2, 1).get("ok", false)), "attack at 1 Debt")
	assert_eq(int(engine2.state.get_player(1)["life"]), 24, "below threshold does not lose life")
	assert_eq(DerivedState.get_player_counter(engine2.state.get_player(1), "debt"), 1)


func test_street_network_leverage_gain_and_nontoken_destruction() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "und_d_street_network", "underworld")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var p1: Dictionary = engine.state.get_player(0)
	_gain_leverage(engine, 0)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 2, "gain 1 Leverage + 1 additional")
	assert_eq(p1.get("counters", {}).get("command", 0), 0, "no unrelated counter gained")
	_gain_leverage(engine, 0)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 3, "second Leverage gain same turn no extra")
	# Friendly non-token Unit destroyed -> Citizen once per turn.
	var unit := Fixture._spawn_on_battlefield(engine, 0, Fixture._unit_runtime("crew", "underworld", 1, 1), true, false)
	var unit2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("crew_2", "underworld", 1, 1), true, false
	)
	_destroy_card(engine, 0, unit)
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 1, "destroyed non-token Unit creates Citizen")
	_destroy_card(engine, 0, unit2)
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 1, "second friendly death same turn no Citizen")
	# Need a fresh turn to prove token-specific destruction guard does not
	# trigger and does not consume the once-per-turn non-token trigger.
	var engine2 = _doctrine_engine(dev, "und_d_street_network", "underworld")
	assert_true(Fixture._start_to_development(engine2), "second engine reaches development")
	_make_tokens(engine2, 0, "citizen_token", 1)
	var token_iid2 := Fixture._find_battlefield_card(engine2, 0, "citizen_token")
	assert_true(token_iid2 > 0, "synthetic token exists")
	_destroy_card(engine2, 0, token_iid2)
	assert_eq(_count_tokens(engine2, 0, "citizen_token"), 0, "token destruction does not trigger")
	var real_unit := Fixture._spawn_on_battlefield(
		engine2, 0, Fixture._unit_runtime("crew_3", "underworld", 1, 1), true, false
	)
	_destroy_card(engine2, 0, real_unit)
	assert_eq(_count_tokens(engine2, 0, "citizen_token"), 1, "non-token destruction still triggers afterwards")
	# Opponent unit destroyed does not trigger owner's Street Network.
	var engine3 = _doctrine_engine(dev, "und_d_street_network", "underworld")
	assert_true(Fixture._start_to_development(engine3), "third engine reaches development")
	var opp_unit := Fixture._spawn_on_battlefield(
		engine3, 1, Fixture._unit_runtime("opp_crew", "military", 1, 1), true, false
	)
	_destroy_card(engine3, 1, opp_unit)
	assert_eq(_count_tokens(engine3, 0, "citizen_token"), 0, "opponent unit destruction does not trigger")


func test_long_ledger_spending_leverage_hits_each_opponent_once() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "und_d_long_ledger", "underworld")
	# Three-player FFA to verify each_opponent.
	var p3_cfg := {
		"name": "P3",
		"primary_faction": "commerce",
		"deck_config": Fixture._filler_deck("commerce", 8),
	}
	engine.state.players.append(engine._build_player(2, p3_cfg))
	# Give player 2 a deck? _build_player needs card setup not essential for life-only test; add zone empty fine.
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	var p3: Dictionary = engine.state.get_player(2)
	_set_player_counter(engine, 0, "leverage", 2)
	# Spend 1 Leverage with canonical spend_counter cost reason.
	var events: Array = []
	PlayerCounters.spend_counter(engine, 0, p1, "leverage", 1, events)
	_resolve_triggers(engine)
	assert_eq(int(p1["life"]), 24, "owner does not lose life")
	assert_eq(int(p2["life"]), 23, "opponent 1 loses 1 life")
	assert_eq(int(p3["life"]), 23, "opponent 2 loses 1 life")
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 1)
	# Second spend same turn does not trigger again.
	PlayerCounters.spend_counter(engine, 0, p1, "leverage", 1, events)
	_resolve_triggers(engine)
	assert_eq(int(p2["life"]), 23, "second spend same turn no life loss")
	assert_eq(int(p3["life"]), 23)
	assert_eq(DerivedState.get_player_counter(p1, "leverage"), 0)


func test_long_ledger_ignores_non_cost_leverage_removal_and_opponent_spend() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "und_d_long_ledger", "underworld")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var p2: Dictionary = engine.state.get_player(1)
	_set_player_counter(engine, 0, "leverage", 2)
	# Removing Leverage with a non-cost reason does not trigger "spend Leverage".
	_run_effect(
		engine,
		0,
		[
			{
				"op": "remove_counter",
				"counter": "leverage",
				"amount": 1,
				"target": {"scope": "self", "restrictions": [], "each": true},
			}
		],
		[],
		{}
	)
	assert_eq(int(p2["life"]), 24, "non-cost removal does not trigger")
	# Opponent spending Leverage does not trigger owner's Long Ledger.
	_set_player_counter(engine, 1, "leverage", 2)
	var events: Array = []
	PlayerCounters.spend_counter(engine, 1, p2, "leverage", 1, events)
	_resolve_triggers(engine)
	assert_eq(int(p2["life"]), 24, "opponent spend does not hurt owner/opponents via our doctrine")


func test_doctrine_owner_elimination_stops_triggers_and_static() -> void:
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "gov_d_civic_ledger", "government")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var p1: Dictionary = engine.state.get_player(0)
	var p2: Dictionary = engine.state.get_player(1)
	# Elimination clears the doctrine config.
	p1["life"] = 0
	Elimination.eliminate_player(engine, 0, "test", [])
	var events: Array = []
	TriggerSystem.trigger_event(
		engine, "attacked", [0], {"attacker_seat": 1, "defending_seat": 0, "subject": 0}, events
	)
	assert_eq(DerivedState.get_player_counter(p2, "debt"), 0, "eliminated owner's Doctrine does not trigger")
	# Static conditional doctrine aura also stops (synthetic static doctrine).
	var runtime := {
		"id": "static_doc",
		"name": "Static",
		"faction": "industry",
		"cost": {},
		"effects": [],
		"persistent_effects": [],
		"abilities":
		[
			{
				"kind": "static",
				"name": "Aura",
				"effects":
				[
					{
						"op": "modify_stats",
						"target": {"scope": "friendly_unit", "restrictions": []},
						"power": 1,
						"toughness": 1,
						"duration": "while_source_on_battlefield",
					}
				],
			}
		],
		"has_activated_ability": false,
	}
	var engine2 = (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": "industry",
				"p1_doctrine": runtime,
				"p1_doctrine_id": "static_doc",
			},
		)
	)
	assert_true(Fixture._start_to_development(engine2), "second engine reaches development")
	var unit := Fixture._spawn_on_battlefield(engine2, 0, Fixture._unit_runtime("ally", "industry", 2, 2), true, false)
	StatEffects.recompute(engine2)
	assert_eq(int(engine2.state.card_instances[str(unit)]["power"]), 3, "static Doctrine aura applies")
	Elimination.eliminate_player(engine2, 0, "test", [])
	StatEffects.recompute(engine2)
	assert_eq(int(engine2.state.card_instances[str(unit)]["power"]), 2, "aura stops after elimination")


func test_doctrine_trigger_apnap_ordering_and_shared_limits() -> void:
	var dev := Fixture._load_dev()
	var synthetic := {
		"id": "watch_doc",
		"name": "Watch",
		"faction": "industry",
		"cost": {},
		"effects": [],
		"persistent_effects": [],
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Watch Turn",
				"trigger": "turn_started",
				"once_per_turn": true,
				"effects": [{"op": "gain_life", "amount": 1}],
			}
		],
		"has_activated_ability": false,
	}
	var engine = (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": "industry",
				"p1_doctrine": synthetic.duplicate(true),
				"p1_doctrine_id": "watch_doc",
			},
		)
	)
	# Give P2 the same doctrine config too.
	var p2: Dictionary = engine.state.get_player(1)
	p2["doctrine"] = {"id": "watch_doc", "config": synthetic.duplicate(true)}
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var p1: Dictionary = engine.state.get_player(0)
	# Unconditional turn_started triggered abilities fire for active player first
	# then the other living player in turn order (APNAP).
	# start_to_development starts at 24 -> P1 start turn_started fires for both.
	assert_eq(int(p1["life"]), 25, "active player's Doctrine resolved")
	assert_eq(int(p2["life"]), 25, "other player's Doctrine resolved in APNAP pass")
	var resolved_seats: Array = []
	for raw in engine.event_log:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "ability_trigger_resolved":
			resolved_seats.append(int((raw as Dictionary).get("actor", -1)))
	assert_eq(resolved_seats, [0, 1], "APNAP order active seat first")
	# Once-per-turn limits are per source/seat and per global turn.
	TriggerSystem.trigger_event(engine, "turn_started", [0, 1], {"active_seat": 0}, [])
	assert_eq(int(p1["life"]), 25, "used Doctrine does not retrigger same turn")
	assert_eq(int(p2["life"]), 25, "used Doctrine does not retrigger same turn")


func test_destroyed_and_precollected_trigger_entries_reach_doctrines() -> void:
	# Street Network unit_destroyed event has pre-collected trigger_entries and no
	# trigger_seats; it must still reach the virtual Doctrine source via the
	# generic doctrine pass, and once-per-turn must stop recursive token loops.
	var dev := Fixture._load_dev()
	var engine = _doctrine_engine(dev, "und_d_street_network", "underworld")
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("victim", "underworld", 1, 1), true, false
	)
	_destroy_card(engine, 0, unit)
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 1, "unit_destroyed reached Doctrine")
	# The created Citizen is a token; its permanent_entered events must not loop.
	assert_eq(_count_tokens(engine, 0, "citizen_token"), 1)


func test_triggered_doctrine_target_choice_uses_virtual_source() -> void:
	var dev := Fixture._load_dev()
	var synthetic_def := {
		"schema_version": 2,
		"id": "target_doc",
		"name": "Target Doctrine",
		"faction": "industry",
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Guided Upgrade",
				"trigger": "turn_started",
				"once_per_turn": true,
				"effects": [{"op": "add_counter", "counter": "+1/+1", "amount": 1, "selector": "ally"}],
				"selectors":
				{
					"ally":
					{
						"controller": "friendly",
						"zone": "battlefield",
						"kinds": ["unit"],
						"count": 1,
						"min": 1,
					},
				},
			},
		],
	}
	var runtime: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(synthetic_def)
	var engine = (
		Fixture
		. _new_engine(
			dev,
			{
				"p1_faction": "industry",
				"p1_doctrine": runtime,
				"p1_doctrine_id": "target_doc",
			},
		)
	)
	assert_true(Fixture._start_to_development(engine), "reaches development")
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("target_ally", "industry", 2, 2), true, false
	)
	engine.state.limits = {}
	var trigger_events: Array = []
	TriggerSystem.trigger_event(
		engine, "turn_started", [0], {"active_seat": 0, "event": {"context": {}}}, trigger_events
	)
	var resolve_events: Array = []
	engine._resolve_pending_triggers(resolve_events)
	assert_eq(str(engine.state.pending_decision.get("type", "")), "ability_trigger")
	var resolve_actions := Fixture._legal_actions_of(engine, "resolve_trigger")
	assert_false(resolve_actions.is_empty(), "triggered Doctrine offers legal target choices")
	assert_true(
		bool(Fixture._submit_legal(engine, resolve_actions[0]).get("ok", false)),
		"triggered Doctrine target resolves through virtual source",
	)
	Fixture._drain_pending(engine)
	assert_eq(
		DerivedState.get_card_counter(engine.state.card_instances[str(unit)], "+1/+1"),
		1,
		"triggered Doctrine applied its counter to the chosen target",
	)
