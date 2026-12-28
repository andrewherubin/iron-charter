extends "res://tests/framework/test_case.gd"
## Unified continuous-effect layer + grant_capability primitive:
## static capability grants on cards and Doctrines, conditional recompute,
## runtime temporary/permanent grants, validation, and cleanup.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


func _static_grant_unit(condition: Variant = null, capability: String = "cannot_be_blocked") -> Dictionary:
	return {
		"card_id": "static_grant_lord",
		"name": "Static Grant Lord",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 2,
		"toughness": 2,
		"abilities":
		[
			{
				"kind": "static",
				"name": "Grant Banner",
				"condition": condition,
				"effects":
				[
					{
						"op": "grant_capability",
						"capability": capability,
						"target": {"scope": "friendly_unit", "restrictions": ["other"]},
						"duration": "while_source_on_battlefield",
					}
				],
			}
		],
	}


func test_battlefield_static_grant_capability_condition_toggles_and_is_idempotent() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	var source := (
		Fixture
		. _spawn_on_battlefield(
			engine,
			0,
			_static_grant_unit({"op": "gte", "left": {"op": "ref", "path": "player.self.command"}, "right": 1}),
			true,
			false,
		)
	)
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("unit_ally", "industry", 1, 1), true, false
	)
	var enemy := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("unit_enemy", "military", 1, 1), true, false
	)
	StatEffects.recompute(engine)

	var ally_card: Dictionary = engine.state.card_instances[str(ally)]
	var source_card: Dictionary = engine.state.card_instances[str(source)]
	var enemy_card: Dictionary = engine.state.card_instances[str(enemy)]
	assert_false(CapabilityRules.has_flag(ally_card, "cannot_be_blocked"), "condition false -> no grant")
	assert_false(CapabilityRules.has_flag(source_card, "cannot_be_blocked"), "other restriction excludes source")
	assert_false(CapabilityRules.has_flag(enemy_card, "cannot_be_blocked"), "enemy is not friendly")
	assert_false(ally_card.has("continuous_capability_flags"), "no derived flag field while inactive")

	DerivedState.add_player_counter(engine, engine.state.get_player(0), "command", 1, [], {"seat": 0, "reason": "test"})
	assert_true(CapabilityRules.has_flag(ally_card, "cannot_be_blocked"), "condition true -> grant applies")
	assert_eq(ally_card.get("continuous_capability_flags", []), ["cannot_be_blocked"])
	assert_true(DerivedState.capabilities(ally_card).get("cannot_be_blocked", false))
	assert_false(DerivedState.capabilities(source_card).get("cannot_be_blocked", false), "source excluded by other")
	assert_false(DerivedState.capabilities(enemy_card).get("cannot_be_blocked", false))

	StatEffects.recompute(engine)
	assert_eq(ally_card.get("continuous_capability_flags", []), ["cannot_be_blocked"], "recompute is idempotent")
	StatEffects.recompute(engine)
	DerivedState.remove_player_counter(
		engine, engine.state.get_player(0), "command", 1, [], {"seat": 0, "reason": "test"}
	)
	assert_false(CapabilityRules.has_flag(ally_card, "cannot_be_blocked"), "condition false again -> grant removed")
	assert_false(ally_card.has("continuous_capability_flags"), "derived flag field erased when inactive")
	StatEffects.recompute(engine)
	assert_false(CapabilityRules.has_flag(ally_card, "cannot_be_blocked"), "cleanup stays idempotent")


func test_doctrine_static_grant_capability_uses_shared_condition_evaluator() -> void:
	var dev := Fixture._load_dev()
	var runtime := {
		"id": "conditional_grant_doctrine",
		"name": "Conditional Grant Doctrine",
		"faction": "industry",
		"cost": {},
		"effects": [],
		"persistent_effects": [],
		"abilities":
		[
			{
				"kind": "static",
				"name": "Debt Vanguard",
				"condition": {"op": "gte", "left": {"op": "ref", "path": "player.self.debt"}, "right": 1},
				"effects":
				[
					{
						"op": "grant_capability",
						"capability": "must_be_blocked",
						"target": {"scope": "friendly_unit", "restrictions": []},
						"duration": "while_source_on_battlefield",
					}
				],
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
				"p1_doctrine": runtime,
				"p1_doctrine_id": "conditional_grant_doctrine",
			},
		)
	)
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("doctrine_ally", "industry", 2, 2), true, false
	)
	var enemy := Fixture._spawn_on_battlefield(
		engine, 1, Fixture._unit_runtime("doctrine_enemy", "military", 2, 2), true, false
	)
	StatEffects.recompute(engine)
	var ally_card: Dictionary = engine.state.card_instances[str(ally)]
	var enemy_card: Dictionary = engine.state.card_instances[str(enemy)]
	assert_false(CapabilityRules.has_flag(ally_card, "must_be_blocked"), "no Debt -> doctrine grant off")
	DerivedState.add_player_counter(engine, engine.state.get_player(0), "debt", 1, [], {"seat": 0, "reason": "test"})
	DerivedState.recompute(engine)
	assert_true(CapabilityRules.has_flag(ally_card, "must_be_blocked"), "Debt -> doctrine grant on")
	assert_true(DerivedState.capabilities(ally_card).get("must_be_blocked_effective", false))
	assert_false(CapabilityRules.has_flag(enemy_card, "must_be_blocked"), "opposing unit not targeted")
	DerivedState.remove_player_counter(engine, engine.state.get_player(0), "debt", 1, [], {"seat": 0, "reason": "test"})
	DerivedState.recompute(engine)
	assert_false(CapabilityRules.has_flag(ally_card, "must_be_blocked"), "Debt removed -> grant off")


func test_static_grant_capability_clears_when_source_or_target_leaves_battlefield() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	var source := Fixture._spawn_on_battlefield(engine, 0, _static_grant_unit(null, "cannot_block"), true, false)
	var ally := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("cleanup_ally", "industry", 2, 2), true, false
	)
	StatEffects.recompute(engine)
	var ally_card: Dictionary = engine.state.card_instances[str(ally)]
	assert_true(CapabilityRules.has_flag(ally_card, "cannot_block"), "source present -> grant active")

	ZoneMover.move_card(engine, source, "graveyard", {"events": [], "actor_seat": 0, "reason": "destroyed"})
	assert_false(CapabilityRules.has_flag(ally_card, "cannot_block"), "source left -> grant removed")
	assert_false(ally_card.has("continuous_capability_flags"), "derived flag erased")

	# Re-apply with a new source, then move the target itself out.
	var source2 := Fixture._spawn_on_battlefield(engine, 0, _static_grant_unit(null, "cannot_block"), true, false)
	StatEffects.recompute(engine)
	assert_true(CapabilityRules.has_flag(ally_card, "cannot_block"), "new source restores grant before target leaves")
	ZoneMover.move_card(engine, ally, "graveyard", {"events": [], "actor_seat": 0, "reason": "destroyed"})
	assert_false(ally_card.has("continuous_capability_flags"), "target left -> derived flag cleared")
	var other := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("cleanup_other", "industry", 2, 2), true, false
	)
	StatEffects.recompute(engine)
	assert_false(
		CapabilityRules.has_flag(engine.state.card_instances[str(source2)], "cannot_block"),
		"other restriction still excludes the source itself",
	)
	assert_true(
		CapabilityRules.has_flag(engine.state.card_instances[str(other)], "cannot_block"),
		"remaining friendly unit is granted",
	)
	ZoneMover.move_card(engine, source2, "graveyard", {"events": [], "actor_seat": 0, "reason": "destroyed"})
	assert_false(
		CapabilityRules.has_flag(engine.state.card_instances[str(other)], "cannot_block"),
		"last source leaving clears grant",
	)


func test_runtime_grant_capability_temporary_permanent_validation_and_cleanup() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("runtime_cap_unit", "industry", 2, 2), true, false
	)
	var card: Dictionary = engine.state.card_instances[str(unit)]
	var events: Array = []

	var invalid := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{
				"op": "grant_capability",
				"capability": "not_a_flag",
				"duration": "until_end_of_turn",
				"target": {"scope": "friendly_unit"},
			},
			{},
			events,
			{"instance_id": unit},
		)
	)
	assert_false(bool(invalid.get("ok", false)), "unknown capability rejected")
	assert_eq(str(invalid.get("error", "")), "INVALID_CAPABILITY")
	assert_false(CapabilityRules.has_flag(card, "not_a_flag"))
	var validated_bad := (
		EffectExecutor
		. validate_effect_targets(
			engine,
			0,
			[
				{
					"op": "grant_capability",
					"capability": "not_a_flag",
					"target": {"scope": "friendly_unit"},
				}
			],
			[{"instance_id": unit}],
		)
	)
	assert_false(bool(validated_bad.get("ok", false)), "validation rejects unknown capability")
	assert_eq(str(validated_bad.get("error", "")), "INVALID_CAPABILITY")

	var temporary := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{
				"op": "grant_capability",
				"capability": "cannot_be_blocked",
				"duration": "until_end_of_turn",
				"target": {"scope": "friendly_unit"},
			},
			{},
			events,
			{"instance_id": unit},
		)
	)
	assert_true(bool(temporary.get("ok", false)), "temporary grant applies: %s" % str(temporary))
	assert_true(CapabilityRules.has_flag(card, "cannot_be_blocked"), "temporary flag visible immediately")
	assert_eq(card.get("continuous_capability_flags", []), ["cannot_be_blocked"])
	TurnFlow.clear_until_end_of_turn_effects(engine)
	StatEffects.recompute(engine)
	assert_false(CapabilityRules.has_flag(card, "cannot_be_blocked"), "end-of-turn cleanup removes temporary grant")
	assert_false(card.has("continuous_capability_flags"))

	var permanent := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{
				"op": "grant_capability",
				"capability": "must_attack",
				"duration": "permanent",
				"target": {"scope": "friendly_unit"},
			},
			{},
			events,
			{"instance_id": unit},
		)
	)
	assert_true(bool(permanent.get("ok", false)), "permanent grant applies")
	assert_eq(card.get("granted_capability_flags", []), ["must_attack"], "permanent grant stored on card")
	assert_true(CapabilityRules.has_flag(card, "must_attack"))
	ZoneMover.move_card(engine, unit, "graveyard", {"events": [], "actor_seat": 0, "reason": "destroyed"})
	assert_false(card.has("granted_capability_flags"), "permanent grant cleared when card leaves battlefield")
	assert_false(CapabilityRules.has_flag(card, "must_attack"))

	var source_unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("while_source_unit", "industry", 1, 1), true, false
	)
	var while_target := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("while_target_unit", "industry", 2, 2), true, false
	)
	var while_target_card: Dictionary = engine.state.card_instances[str(while_target)]
	var while_grant := (
		EffectExecutor
		. apply_effect(
			engine,
			0,
			{
				"op": "grant_capability",
				"capability": "must_be_blocked",
				"duration": "while_source_on_battlefield",
				"target": {"scope": "friendly_unit"},
			},
			{"instance_id": source_unit},
			events,
			{"instance_id": while_target},
		)
	)
	assert_true(bool(while_grant.get("ok", false)), "while-source grant applies")
	assert_true(CapabilityRules.has_flag(while_target_card, "must_be_blocked"))
	ZoneMover.move_card(engine, source_unit, "graveyard", {"events": [], "actor_seat": 0, "reason": "destroyed"})
	assert_false(
		CapabilityRules.has_flag(while_target_card, "must_be_blocked"),
		"while-source grant cleared when source leaves battlefield",
	)
	assert_false(while_target_card.has("continuous_capability_flags"))


func test_v2_effect_selector_mapping_preserves_grant_capability_fields() -> void:
	var raw := {
		"kind": "activated",
		"name": "Grant Evasion",
		"timing": "development",
		"cost": {"generic": 0, "pips": {}},
		"effects":
		[
			{
				"op": "grant_capability",
				"selector": "allies",
				"capability": "cannot_be_blocked",
				"duration": "until_end_of_turn",
			}
		],
		"selectors":
		{
			"allies":
			{
				"controller": "friendly",
				"zone": "battlefield",
				"kinds": ["unit"],
				"count": 1,
				"min": 1,
			}
		},
	}
	var mapped: Dictionary = ContentRuntimeScript._map_ability(ContentRuntimeScript._v2_ability_to_legacy_raw(raw))
	var effects: Array = mapped.get("effects", [])
	assert_eq(effects.size(), 1)
	var effect: Dictionary = effects[0]
	assert_eq(str(effect.get("op", "")), "grant_capability")
	assert_eq(str(effect.get("capability", "")), "cannot_be_blocked")
	assert_eq(str(effect.get("duration", "")), "until_end_of_turn")
	var target: Dictionary = effect.get("target", {})
	assert_eq(str(target.get("scope", "")), "friendly_unit")
	assert_eq(str(target.get("min", "")), "1")
