extends "res://tests/framework/test_case.gd"
## Generic conditional static ability support: static modify_stats abilities on
## cards and persistent Doctrine sources may carry closed expression conditions
## (ability-level and effect-level) evaluated by the shared ExpressionEvaluator
## on every DerivedState recomputation.

const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")


func _conditional_static_unit(power: int, toughness: int, condition: Dictionary) -> Dictionary:
	return {
		"card_id": "conditional_lord",
		"name": "Conditional Lord",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities":
		[
			{
				"kind": "static",
				"name": "Conditional Banner",
				"condition": condition,
				"effects":
				[
					{
						"op": "modify_stats",
						"target": {"scope": "friendly_unit", "restrictions": ["other"]},
						"power": 1,
						"toughness": 2,
						"duration": "while_source_on_battlefield",
					}
				],
			}
		],
	}


func test_card_static_ability_condition_toggles_aura_from_player_counter() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	var owner := (
		Fixture
		. _spawn_on_battlefield(
			engine,
			0,
			_conditional_static_unit(
				2, 2, {"op": "gte", "left": {"op": "ref", "path": "player.self.command"}, "right": 1}
			),
			true,
			false,
		)
	)
	var ally := Fixture._spawn_on_battlefield(engine, 0, Fixture._unit_runtime("ally", "industry", 1, 1), true, false)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(ally)]["power"]), 1, "condition false -> no aura")
	assert_eq(int(engine.state.card_instances[str(ally)]["toughness"]), 1)
	# Gaining the referenced public counter recomputes and turns the static effect on.
	DerivedState.add_player_counter(engine, engine.state.get_player(0), "command", 1, [], {"seat": 0, "reason": "test"})
	assert_eq(int(engine.state.card_instances[str(ally)]["power"]), 2, "condition true -> +1/+2 aura")
	assert_eq(int(engine.state.card_instances[str(ally)]["toughness"]), 3)
	assert_eq(int(engine.state.card_instances[str(owner)]["power"]), 2, "other filter excludes source")
	# Removing the counter turns it off again.
	DerivedState.remove_player_counter(
		engine, engine.state.get_player(0), "command", 1, [], {"seat": 0, "reason": "test"}
	)
	assert_eq(int(engine.state.card_instances[str(ally)]["power"]), 1, "condition false again")
	assert_eq(int(engine.state.card_instances[str(ally)]["toughness"]), 1)


func test_card_static_ability_condition_can_count_battlefield_units() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	var lord := (
		Fixture
		. _spawn_on_battlefield(
			engine,
			0,
			{
				"card_id": "unit_lord",
				"name": "Unit Lord",
				"kind": "unit",
				"factions": ["industry"],
				"cost": {"generic": 0, "pips": {}},
				"power": 2,
				"toughness": 2,
				"abilities":
				[
					{
						"kind": "static",
						"name": "Three Unit Banner",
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
									"kinds": ["unit"],
									"all": true,
								},
							},
							"right": 3,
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
			},
			true,
			false,
		)
	)
	var ally1 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("ally_1", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(ally1)]["power"]), 1, "only 2 units -> condition false")
	var ally2 := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("ally_2", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(ally1)]["power"]), 2, "3 units -> aura active")
	assert_eq(int(engine.state.card_instances[str(lord)]["power"]), 3, "all scope includes source")
	assert_eq(int(engine.state.card_instances[str(ally2)]["power"]), 2)


func test_doctrine_static_ability_condition_uses_shared_expression_evaluator() -> void:
	var dev := Fixture._load_dev()
	var runtime := {
		"id": "conditional_static_doctrine",
		"name": "Conditional Static Doctrine",
		"faction": "industry",
		"cost": {},
		"effects": [],
		"persistent_effects": [],
		"abilities":
		[
			{
				"kind": "static",
				"name": "Debt Discipline",
				"condition": {"op": "gte", "left": {"op": "ref", "path": "player.self.debt"}, "right": 1},
				"effects":
				[
					{
						"op": "modify_stats",
						"target": {"scope": "friendly_unit", "restrictions": []},
						"power": 0,
						"toughness": 1,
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
				"p1_doctrine_id": "conditional_static_doctrine",
			},
		)
	)
	var unit := Fixture._spawn_on_battlefield(
		engine, 0, Fixture._unit_runtime("doctrine_ally", "industry", 1, 1), true, false
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(unit)]["toughness"]), 1, "no Debt -> static condition false")
	DerivedState.add_player_counter(engine, engine.state.get_player(0), "debt", 1, [], {"seat": 0, "reason": "test"})
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(unit)]["toughness"]), 2, "Debt -> conditional +0/+1 aura applies")
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(unit)]["toughness"]), 2, "recompute is idempotent")
	DerivedState.remove_player_counter(engine, engine.state.get_player(0), "debt", 1, [], {"seat": 0, "reason": "test"})
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(unit)]["toughness"]), 1, "condition false -> aura removed")


func test_effect_level_condition_on_static_modify_stats() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "industry"})
	var source := (
		Fixture
		. _spawn_on_battlefield(
			engine,
			0,
			{
				"card_id": "effect_cond_unit",
				"name": "Effect Condition Unit",
				"kind": "unit",
				"factions": ["industry"],
				"cost": {"generic": 0, "pips": {}},
				"power": 1,
				"toughness": 1,
				"abilities":
				[
					{
						"kind": "static",
						"name": "Effect-level condition",
						"effects":
						[
							{
								"op": "modify_stats",
								"condition":
								{
									"op": "gte",
									"left": {"op": "ref", "path": "player.self.leverage"},
									"right": 2,
								},
								"target": {"scope": "self", "restrictions": []},
								"power": 2,
								"toughness": 2,
								"duration": "while_source_on_battlefield",
							}
						],
					}
				],
			},
			true,
			false,
		)
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(source)]["power"]), 1, "effect condition false")
	DerivedState.add_player_counter(
		engine, engine.state.get_player(0), "leverage", 2, [], {"seat": 0, "reason": "test"}
	)
	StatEffects.recompute(engine)
	assert_eq(int(engine.state.card_instances[str(source)]["power"]), 3, "effect condition true -> +2/+2")
	assert_eq(int(engine.state.card_instances[str(source)]["toughness"]), 3)
