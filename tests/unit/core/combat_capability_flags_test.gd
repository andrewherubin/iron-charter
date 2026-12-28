extends "res://tests/framework/test_case.gd"
## Combat capability flags expansion: intrinsic card/Leader flags, cannot_be_blocked
## (evasion precedence), must_be_blocked forced-block declaration semantics, legal
## action enumeration, skip rejection, AI helpers, and vignette interactions with
## Conscript/must_attack, Vigil, Breakthrough, and Pin.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


func _config() -> Dictionary:
	return {
		"match_id": "combat_flags",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": []},
			{"name": "P2", "primary_faction": "military", "deck_config": []},
		],
	}


func _start():
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	return engine


func _to_combat(engine) -> void:
	for _i in range(3):
		var result: Dictionary = engine.submit_action(
			{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
		)
		assert_true(result.get("ok", false), "advance to combat: %s" % str(result))
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)


func _spawn(engine, seat: int, iid: int, power: int = 2, toughness: int = 2, options: Dictionary = {}) -> int:
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card := {
		"instance_id": iid,
		"card_id": "unit_%d" % iid,
		"name": "Unit %d" % iid,
		"kind": "unit",
		"factions": ["industry" if seat == 0 else "military"],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"base_power": power,
		"base_toughness": toughness,
		"abilities": [],
		"abilities_used": {},
		"effects": [],
		"trigger": "",
		"may": false,
		"owner_seat": seat,
		"controller_seat": seat,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"counters": {},
		"statuses": {},
	}
	for key in options.keys():
		var value = options[key]
		if value is Dictionary or value is Array:
			card[key] = value.duplicate(true)
		else:
			card[key] = value
	engine.state.card_instances[str(iid)] = card
	return iid


func _declare(engine, attackers: Array) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": attackers},
			}
		)
	)


func _assign(engine, actor: int, assignments: Array) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "assign_blockers",
				"payload": {"assignments": assignments},
			}
		)
	)


func _skip(engine, actor: int) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "skip_blocks",
				"payload": {},
			}
		)
	)


func _resolve(engine, actor: int = 0, payload: Dictionary = {}) -> Dictionary:
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": actor,
				"type": "resolve_combat",
				"payload": payload,
			}
		)
	)


func _legal_types(engine, actor: int = -1) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary:
			if actor >= 0 and int((raw as Dictionary).get("actor", -1)) != actor:
				continue
			out.append(str((raw as Dictionary).get("type", "")))
	return out


func _legal_block_actions(engine, actor: int) -> Array:
	var out: Array = []
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "assign_blockers":
			if int((raw as Dictionary).get("actor", -1)) == actor:
				out.append(raw)
	return out


func _has_assignment(action: Dictionary, blocker_id: int, attacker_id: int) -> bool:
	var assignments = (action.get("payload", {}) as Dictionary).get("assignments", [])
	for raw in assignments:
		if (
			raw is Dictionary
			and int((raw as Dictionary).get("blocker_instance_id", -1)) == blocker_id
			and int((raw as Dictionary).get("attacker_instance_id", -1)) == attacker_id
		):
			return true
	return false


func test_capability_flag_vocabulary_is_registry_driven_and_consistent() -> void:
	var file := FileAccess.open("res://data/content/effect-vocabulary.json", FileAccess.READ)
	assert_true(file != null, "registry file must be readable")
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Dictionary)
	var registry_ids: Array = []
	for entry in (parsed as Dictionary).get("capability_flags", []):
		if entry is Dictionary and str((entry as Dictionary).get("status", "")) == "launch":
			registry_ids.append(str((entry as Dictionary).get("id", "")))
	registry_ids.sort()
	var rules_ids: Array = CapabilityRules.flag_ids()
	rules_ids.sort()
	assert_eq(rules_ids, registry_ids, "CapabilityRules definitions mirror registry launch flags")
	var derived_ids: Array = DerivedState.CAPABILITY_FLAGS.duplicate()
	derived_ids.sort()
	assert_eq(derived_ids, registry_ids, "DerivedState flag constants mirror registry")
	var probe_ids: Array = ScenarioProbeVocab.CAPABILITY_FLAG_IDS.duplicate()
	probe_ids.sort()
	assert_eq(probe_ids, registry_ids, "scenario probe flag list mirrors registry")
	for flag_id in registry_ids:
		var def := CapabilityRules.definition(str(flag_id))
		assert_true(not def.is_empty(), "capability %s has a display/rule definition" % str(flag_id))
		var modifiers = def.get("modifiers", [])
		assert_true(
			modifiers is Array and not (modifiers as Array).is_empty(),
			"capability %s declares modifiers" % str(flag_id)
		)


func test_intrinsic_card_and_leader_flags_round_trip_runtime_and_projection() -> void:
	var card_def := {
		"schema_version": 2,
		"id": "ind_v2_evasive_worker",
		"name": "Evasive Worker",
		"generation": "gen-01",
		"factions": ["industry"],
		"tier": "tier_1",
		"type": "unit",
		"cost": {"generic": 1, "pips": {"industry": 1}},
		"stats": {"power": 2, "toughness": 2},
		"rules_text": "",
		"abilities": [],
		"capability_flags": ["must_be_blocked", "cannot_be_blocked"],
		"tags": ["test"],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(card_def)
	assert_eq(runtime.get("capability_flags", []), ["cannot_be_blocked", "must_be_blocked"])
	var leader_def := {
		"schema_version": 2,
		"id": "ind_l_probe",
		"name": "Probe Leader",
		"generation": "gen-01",
		"faction": "industry",
		"cost": {"generic": 1, "pips": {"industry": 1}},
		"stats": {"power": 2, "toughness": 3},
		"rules_text": "",
		"abilities": [{"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 1}]}],
		"capability_flags": ["cannot_be_blocked", "must_attack"],
		"tags": ["test"],
		"tier": "leader",
	}
	var leader_runtime: Dictionary = ContentRuntimeScript.leader_def_to_runtime(leader_def)
	assert_eq(leader_runtime.get("capability_flags", []), ["cannot_be_blocked", "must_attack"])
	var engine = _start()
	var card_iid: int = engine._create_card_instance(0, runtime, "battlefield")
	engine.state.get_player(0)["zones"]["battlefield"].append(card_iid)
	var card: Dictionary = engine.state.card_instances[str(card_iid)]
	card["ready"] = true
	card["zone"] = "battlefield"
	var caps := DerivedState.capabilities(card, 0)
	assert_true(bool(caps.get("cannot_be_blocked", false)))
	assert_true(bool(caps.get("must_be_blocked", false)))
	assert_false(bool(caps.get("must_be_blocked_effective", true)), "cannot_be_blocked takes precedence")
	var view: Dictionary = engine.get_player_view(1)
	var projected := _find_view_card(view, card_iid)
	assert_eq(projected.get("capability_flags", []), ["cannot_be_blocked", "must_be_blocked"])
	var leader_iid: int = engine._create_card_instance(0, leader_runtime, "battlefield")
	engine.state.get_player(0)["zones"]["battlefield"].append(leader_iid)
	var leader_card: Dictionary = engine.state.card_instances[str(leader_iid)]
	leader_card["zone"] = "battlefield"
	leader_card["ready"] = true
	var leader_caps := DerivedState.capabilities(leader_card, 0)
	assert_true(bool(leader_caps.get("cannot_be_blocked", false)))
	assert_true(bool(leader_caps.get("must_attack", false)))
	# Extension seam: future grant_capability effects/static auras can add flags
	# through granted_capability_flags without changing combat/UI/AI callers.
	card["granted_capability_flags"] = ["must_attack"]
	assert_true(CapabilityRules.has_flag(card, "must_attack"))
	assert_true(CapabilityRules.flags(card).has("must_attack"))


func _find_view_card(view: Dictionary, instance_id: int) -> Dictionary:
	for raw_player in view.get("players", []):
		if raw_player is Dictionary:
			var zones = (raw_player as Dictionary).get("zones", {})
			var bf = zones.get("battlefield", {}) if zones is Dictionary else {}
			for raw_card in bf.get("cards", []) if bf is Dictionary else []:
				if raw_card is Dictionary and int((raw_card as Dictionary).get("instance_id", -1)) == instance_id:
					return raw_card
	return {}


func test_cannot_be_blocked_rejects_block_assignment_and_deals_full_damage() -> void:
	var engine = _start()
	var attacker := _spawn(engine, 0, 900, 3, 2, {"capability_flags": ["cannot_be_blocked"]})
	_spawn(engine, 1, 901, 1, 3)
	_to_combat(engine)
	assert_true(_declare(engine, [{"instance_id": attacker, "target_seat": 1}]).get("ok", false))
	assert_true(_legal_block_actions(engine, 1).is_empty(), "no legal block assignment targets an unblockable attacker")
	assert_true(_legal_types(engine, 1).has("skip_blocks"), "skip blocks remains legal without must_be_blocked")
	var rejected := _assign(engine, 1, [{"blocker_instance_id": 901, "attacker_instance_id": 900}])
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "UNBLOCKABLE_ATTACKER")
	# Direct engine validation retry for the same setup uses forced block path below;
	# advance by skipping and resolving: full power hits the player, blocker survives.
	assert_true(_skip(engine, 1).get("ok", false))
	assert_true(_resolve(engine).get("ok", false))
	assert_eq(int(engine.state.get_player(1).get("life", 0)), 27)
	assert_eq(int(engine.state.card_instances["901"].get("damage", -1)), 0)


func test_cannot_be_blocked_plus_must_be_blocked_uses_evasion_precedence() -> void:
	var engine = _start()
	var attacker := _spawn(engine, 0, 910, 2, 2, {"capability_flags": ["cannot_be_blocked", "must_be_blocked"]})
	_spawn(engine, 1, 911, 1, 2)
	_to_combat(engine)
	assert_true(_declare(engine, [{"instance_id": attacker, "target_seat": 1}]).get("ok", false))
	var defender_legal: Array = _legal_types(engine, 1)
	assert_true(defender_legal.has("skip_blocks"), "must_be_blocked ignored when cannot_be_blocked present")
	assert_false(defender_legal.has("assign_blockers"), "unblockable attacker cannot be assigned a blocker")
	var attacker_skip := _skip(engine, 0)
	assert_false(attacker_skip.get("ok", true), "attacker cannot submit defender skip_blocks")
	assert_eq(str(attacker_skip.get("error", "")), "NOT_DEFENDING_PLAYER")
	assert_true(_skip(engine, 1).get("ok", false), "defender may skip blocks when no effective must_be_blocked demand")
	assert_true(_resolve(engine).get("ok", false))
	assert_eq(int(engine.state.get_player(1).get("life", 0)), 28)


func test_must_be_blocked_rejects_skip_and_uncovered_assignment() -> void:
	var engine = _start()
	var taunt := _spawn(engine, 0, 920, 2, 2, {"capability_flags": ["must_be_blocked"]})
	var other := _spawn(engine, 0, 921, 2, 2)
	_spawn(engine, 1, 922, 1, 3)
	_to_combat(engine)
	assert_true(
		(
			_declare(
				engine,
				[
					{"instance_id": taunt, "target_seat": 1},
					{"instance_id": other, "target_seat": 1},
				]
			)
			. get("ok", false)
		)
	)
	var defender_legal: Array = _legal_types(engine, 1)
	assert_false(
		defender_legal.has("skip_blocks"), "defender cannot skip while must_be_blocked attacker has legal blockers"
	)
	assert_false(_legal_types(engine, 0).has("skip_blocks"), "attacker cannot skip all blocks across a requirement")
	var skip_defender := _skip(engine, 1)
	assert_false(skip_defender.get("ok", true))
	assert_eq(str(skip_defender.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	var skip_attacker := _skip(engine, 0)
	assert_false(skip_attacker.get("ok", true))
	assert_eq(str(skip_attacker.get("error", "")), "NOT_DEFENDING_PLAYER")
	var wrong_target := _assign(engine, 1, [{"blocker_instance_id": 922, "attacker_instance_id": other}])
	assert_false(wrong_target.get("ok", true))
	assert_eq(str(wrong_target.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	var block_actions: Array = _legal_block_actions(engine, 1)
	assert_true(block_actions.size() >= 1, "at least one legal covering block action exists")
	for raw_action in block_actions:
		assert_true(
			_has_assignment(raw_action as Dictionary, 922, taunt),
			"every legal block action covers the must_be_blocked attacker",
		)
	var valid := _assign(engine, 1, [{"blocker_instance_id": 922, "attacker_instance_id": taunt}])
	assert_true(valid.get("ok", false), "blocking the must_be_blocked attacker succeeds: %s" % str(valid))
	assert_true(_resolve(engine).get("ok", false))
	assert_eq(int(engine.state.card_instances["922"].get("damage", -1)), 2)
	assert_eq(int(engine.state.get_player(1).get("life", 0)), 28, "unblocked non-must attacker still hits")


func test_multiple_must_be_blocked_attackers_prioritize_declaration_order_and_blocker_limit() -> void:
	# Two must_be_blocked attackers, one legal blocker: first declared is required.
	var engine = _start()
	var first := _spawn(engine, 0, 930, 2, 2, {"capability_flags": ["must_be_blocked"]})
	var second := _spawn(engine, 0, 931, 2, 2, {"capability_flags": ["must_be_blocked"]})
	var blocker := _spawn(engine, 1, 932, 1, 3)
	_to_combat(engine)
	assert_true(
		(
			_declare(
				engine,
				[
					{"instance_id": first, "target_seat": 1},
					{"instance_id": second, "target_seat": 1},
				]
			)
			. get("ok", false)
		)
	)
	var assign_second := _assign(engine, 1, [{"blocker_instance_id": blocker, "attacker_instance_id": second}])
	assert_false(assign_second.get("ok", true), "blocking the later attacker leaves the first uncovered")
	assert_eq(str(assign_second.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	var assign_first := _assign(engine, 1, [{"blocker_instance_id": blocker, "attacker_instance_id": first}])
	assert_true(assign_first.get("ok", false), "blocking the first-declared attacker satisfies the requirement")
	# Two must_be_blocked attackers, two legal blockers: both must be blocked.
	var engine2 = _start()
	var first2 := _spawn(engine2, 0, 940, 2, 2, {"capability_flags": ["must_be_blocked"]})
	var second2 := _spawn(engine2, 0, 941, 2, 2, {"capability_flags": ["must_be_blocked"]})
	var blocker_a := _spawn(engine2, 1, 942, 1, 3)
	var blocker_b := _spawn(engine2, 1, 943, 1, 3)
	_to_combat(engine2)
	assert_true(
		(
			_declare(
				engine2,
				[
					{"instance_id": first2, "target_seat": 1},
					{"instance_id": second2, "target_seat": 1},
				]
			)
			. get("ok", false)
		)
	)
	var partial := _assign(engine2, 1, [{"blocker_instance_id": blocker_a, "attacker_instance_id": first2}])
	assert_false(partial.get("ok", true), "only one of two required attackers covered")
	assert_eq(str(partial.get("error", "")), "MUST_BE_BLOCKED_REQUIRED")
	var actions: Array = _legal_block_actions(engine2, 1)
	for raw_action in actions:
		var action: Dictionary = raw_action
		assert_true(
			_has_assignment(action, blocker_a, first2) or _has_assignment(action, blocker_b, first2),
			"every legal action blocks first attacker",
		)
		assert_true(
			_has_assignment(action, blocker_a, second2) or _has_assignment(action, blocker_b, second2),
			"every legal action blocks second attacker",
		)
	var full := _assign(
		engine2,
		1,
		[
			{"blocker_instance_id": blocker_a, "attacker_instance_id": first2},
			{"blocker_instance_id": blocker_b, "attacker_instance_id": second2},
		]
	)
	assert_true(full.get("ok", false), "covering both required attackers succeeds: %s" % str(full))


func test_must_be_blocked_without_legal_blocker_allows_skip() -> void:
	var engine = _start()
	var taunt := _spawn(engine, 0, 950, 2, 2, {"capability_flags": ["must_be_blocked"]})
	_spawn(engine, 1, 951, 1, 2, {"capability_flags": ["cannot_block"]})
	_to_combat(engine)
	assert_true(_declare(engine, [{"instance_id": taunt, "target_seat": 1}]).get("ok", false))
	assert_true(_legal_types(engine, 1).has("skip_blocks"), "no legal blocker -> skip allowed")
	assert_true(_skip(engine, 1).get("ok", false))
	assert_true(_resolve(engine).get("ok", false))
	assert_eq(int(engine.state.get_player(1).get("life", 0)), 28)


func test_must_be_blocked_works_with_vigil_breakthrough_pin_and_forced_attackers() -> void:
	# Vigil applies in the block window on a mandatory block; Breakthrough-capable
	# unblockable attacker ignores blockers and deals full power.
	var engine = _start()
	var taunt := _spawn(
		engine,
		0,
		960,
		4,
		4,
		{
			"capability_flags": ["must_be_blocked", "must_attack"],
			"keywords": [{"id": "breakthrough", "params": {"n": 2}}]
		}
	)
	var blocker := _spawn(
		engine,
		1,
		961,
		1,
		3,
		{
			"abilities":
			[
				{
					"kind": "triggered",
					"name": "Vigil 2",
					"trigger": "unit_blocks",
					"effects":
					[
						{
							"op": "modify_stats",
							"power": -2,
							"toughness": 0,
							"duration": "until_end_of_turn",
							"target_from": "event_attacker"
						}
					]
				}
			]
		}
	)
	_to_combat(engine)
	# must_attack forces the attacker to be declared; must_be_blocked then requires the block.
	var legal_attack := false
	for raw in LegalActionsScript.list_legal_actions(engine):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "declare_attackers":
			legal_attack = true
	assert_true(legal_attack, "forced attack declaration offered")
	assert_true(_declare(engine, [{"instance_id": taunt, "target_seat": 1}]).get("ok", false))
	assert_false(_legal_types(engine, 1).has("skip_blocks"))
	var valid := _assign(engine, 1, [{"blocker_instance_id": blocker, "attacker_instance_id": taunt}])
	assert_true(valid.get("ok", false), "mandatory block accepted: %s" % str(valid))
	assert_true(_resolve(engine).get("ok", false))
	# Vigil reduced 4 -> 2; lethal on 1/3 blocker is 3, so excess = 2-3 -> 0 to player via Breakthrough.
	assert_eq(int(engine.state.card_instances["961"].get("damage", -1)), 2)
	assert_eq(int(engine.state.get_player(1).get("life", 0)), 30)
	# Pinned cannot_be_blocked attacker can still be declared? Pin blocks attack declarations.
	var engine2 = _start()
	var pinned := _spawn(engine2, 0, 970, 2, 2, {"capability_flags": ["must_be_blocked"], "statuses": {"pinned": true}})
	_spawn(engine2, 1, 971, 1, 2)
	_to_combat(engine2)
	var pinned_declaration := _declare(engine2, [{"instance_id": pinned, "target_seat": 1}])
	assert_false(pinned_declaration.get("ok", true), "pinned unit cannot attack")
	# Unblockable + Breakthrough attacker deals full power when unblocked (Breakthrough no extra).
	var engine3 = _start()
	var unblockable := _spawn(
		engine3,
		0,
		980,
		5,
		2,
		{"capability_flags": ["cannot_be_blocked"], "keywords": [{"id": "breakthrough", "params": {"n": 2}}]}
	)
	_spawn(engine3, 1, 981, 1, 1)
	_to_combat(engine3)
	assert_true(_declare(engine3, [{"instance_id": unblockable, "target_seat": 1}]).get("ok", false))
	assert_true(_skip(engine3, 1).get("ok", false))
	assert_true(_resolve(engine3).get("ok", false))
	assert_eq(int(engine3.state.get_player(1).get("life", 0)), 25)


func test_capability_filters_compose_with_conditional_static_aura() -> void:
	# Main's shared static-aura condition evaluator can count blockers via the
	# capability-backed `can_block` filter; a cannot_block source turns the aura
	# off until a legal blocker exists, and pinning that blocker turns it off again.
	var engine = _start()
	var lord := _spawn(
		engine,
		0,
		990,
		2,
		2,
		{
			"capability_flags": ["cannot_block"],
			"abilities":
			[
				{
					"kind": "static",
					"name": "Shield Wall",
					"condition":
					{
						"op": "gte",
						"left":
						{
							"op": "count",
							"selector":
							{
								"controller": "friendly",
								"zone": "battlefield",
								"kinds": ["unit", "leader"],
								"filters": ["can_block"],
							},
						},
						"right": 1,
					},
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
		}
	)
	DerivedState.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(lord)].get("power", 0)), 2, "no legal blocker -> aura off")
	var ally := _spawn(engine, 0, 991, 1, 1)
	DerivedState.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(lord)].get("power", 0)), 3, "legal blocker ally -> aura on")
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 2)
	var ally_card: Dictionary = engine.state.card_instances[str(ally)]
	ally_card["pinned"] = true
	DerivedState.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(lord)].get("power", 0)), 2, "pinned blocker no longer can_block")
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 1)
