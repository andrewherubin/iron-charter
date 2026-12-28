extends "res://tests/framework/test_case.gd"
## RESET-11 ExpressionEvaluator acceptance tests (every launch operator).

const Fixture = preload("res://tests/unit/core/selector_test_fixture.gd")
const ExpressionEvaluatorScript = preload("res://src/core/expression_evaluator.gd")
const TriggerSystemScript = preload("res://src/core/trigger_system.gd")


func _fixture() -> Dictionary:
	var engine = Fixture.new_engine(2)
	var state = engine.state
	state.turn_number = 5
	state.active_seat = 0
	state.players[0]["debt"] = 2
	state.players[0]["counters"] = {"leverage": 3}
	state.players[1]["debt"] = 1
	Fixture.add_card(
		engine,
		0,
		700,
		"battlefield",
		{
			"power": 3,
			"base_power": 1,
			"toughness": 2,
			"base_toughness": 1,
			"counters": {"+1/+1": 2},
			"statuses": {"pinned": true},
			"keywords": ["muster"]
		}
	)
	Fixture.add_card(engine, 0, 701, "battlefield", {"is_token": true})
	Fixture.add_card(engine, 1, 702, "battlefield", {"power": 2, "toughness": 1})
	Fixture.add_card(engine, 1, 703, "battlefield", {"kind": "leader", "power": 1, "toughness": 1})
	Fixture.add_card(engine, 0, 704, "hand", {"face_up": false})
	Fixture.add_card(engine, 1, 705, "hand", {"face_up": false, "card_id": "SECRET_EXPR", "power": 0})
	return {"engine": engine, "state": state}


func _cond(state, expr: Variant, context: Dictionary = {}) -> bool:
	return ExpressionEvaluatorScript.evaluate_condition(state, 0, expr, context)


func _value(state, expr: Variant, context: Dictionary = {}) -> Variant:
	return ExpressionEvaluatorScript.evaluate_value(state, 0, expr, context)


func test_logical_and_comparison_operators() -> void:
	var fixture := _fixture()
	var state = fixture["state"]
	assert_true(_cond(state, null))
	assert_true(_cond(state, ""))
	assert_true(_cond(state, true))
	assert_false(_cond(state, false))
	assert_true(_cond(state, {"op": "all", "args": [true, true]}))
	assert_false(_cond(state, {"op": "all", "args": [true, false]}))
	assert_false(_cond(state, {"op": "all", "args": []}))
	assert_false(_cond(state, {"op": "all", "args": [true, {"op": "bogus"}]}))
	assert_false(_cond(state, {"op": "any", "args": [false, false]}))
	assert_true(_cond(state, {"op": "any", "args": [false, true]}))
	assert_false(_cond(state, {"op": "any", "args": []}))
	assert_false(_cond(state, {"op": "any", "args": [true, {"op": "bogus"}]}))
	assert_true(_cond(state, {"op": "not", "arg": false}))
	assert_false(_cond(state, {"op": "not", "arg": true}))
	assert_false(_cond(state, {"op": "not", "arg": {"op": "bogus"}}))
	assert_false(_cond(state, {"op": "not"}))
	assert_true(_cond(state, {"op": "eq", "left": 2, "right": 2}))
	assert_false(_cond(state, {"op": "eq", "left": 2, "right": 3}))
	assert_true(_cond(state, {"op": "neq", "left": 2, "right": 3}))
	assert_false(_cond(state, {"op": "neq", "left": 2, "right": 2}))
	assert_true(_cond(state, {"op": "lt", "left": 2, "right": 3}))
	assert_false(_cond(state, {"op": "lt", "left": 3, "right": 3}))
	assert_true(_cond(state, {"op": "lte", "left": 3, "right": 3}))
	assert_true(_cond(state, {"op": "gt", "left": 4, "right": 3}))
	assert_false(_cond(state, {"op": "gt", "left": 3, "right": 3}))
	assert_true(_cond(state, {"op": "gte", "left": 3, "right": 3}))
	assert_true(_cond(state, {"op": "eq", "left": "a", "right": "a"}))
	assert_true(_cond(state, {"op": "lt", "left": "a", "right": "b"}))
	assert_true(_cond(state, {"op": "eq", "left": true, "right": true}))
	assert_false(_cond(state, {"op": "eq", "left": 1, "right": true}))
	assert_false(
		_cond(state, {"op": "eq", "left": {"op": "bogus", "x": 1}, "right": 1}), "invalid operands fail closed"
	)
	assert_false(_cond(state, {"op": "gt", "args": [1]}))
	assert_false(_cond(state, {"op": "cmp", "left": 1, "right": 1}))
	assert_eq(_value(state, {"op": "gte", "left": 2, "right": 1}), true)
	assert_eq(
		_value(
			state, {"op": "count", "selector": {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"]}}
		),
		2
	)


func test_count_ref_card_kind_event_field_and_predicates() -> void:
	var fixture := _fixture()
	var state = fixture["state"]
	var event_context := {
		"source_instance_id": 700,
		"target_card": 702,
		"event": {"amount": 3, "context": {"defending_seat": 1}},
		"defending_seat": 1
	}
	var opposing_units := {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"]}
	assert_eq(_value(state, {"op": "count", "selector": opposing_units}, event_context), 2)
	assert_true(
		_cond(state, {"op": "gte", "left": {"op": "count", "selector": opposing_units}, "right": 2}, event_context)
	)
	var slot_context := event_context.duplicate(true)
	slot_context["resolved_slots"] = {"enemy": {"ok": true, "option_ids": [702, 703], "selected_ids": [702]}}
	assert_eq(_value(state, {"op": "count", "slot": "enemy"}, slot_context), 2)
	assert_eq(_value(state, {"op": "ref", "path": "slot.enemy.count"}, slot_context), 2)
	assert_eq(_value(state, {"op": "ref", "path": "slot.enemy.selected"}, slot_context), 1)
	slot_context["selectors"] = {"enemy": opposing_units}
	assert_eq(_value(state, {"op": "count", "slot": "enemy"}, slot_context), 2)
	assert_eq(_value(state, {"op": "ref", "path": "event.amount"}, event_context), 3)
	assert_eq(_value(state, {"op": "event_field", "field": "amount"}, event_context), 3)
	assert_eq(_value(state, {"op": "event_field", "field": "defending_seat"}, event_context), 1)
	assert_eq(_value(state, {"op": "ref", "path": "source.power"}, event_context), 3)
	assert_eq(_value(state, {"op": "ref", "path": "target.power"}, event_context), 2)
	assert_eq(_value(state, {"op": "ref", "path": "stat.power"}, event_context), 2)
	assert_eq(_value(state, {"op": "ref", "path": "stat.toughness"}, event_context), 1)
	assert_eq(_value(state, {"op": "ref", "path": "counter.+1/+1"}, {"target_card": 700}), 2)
	assert_eq(_value(state, {"op": "ref", "path": "player.life"}, event_context), 30)
	assert_eq(_value(state, {"op": "ref", "path": "player.defending_player.debt"}, event_context), 1)
	assert_eq(_value(state, {"op": "ref", "path": "turn_number"}, event_context), 5)
	assert_eq(_value(state, {"op": "ref", "path": "active_seat"}, event_context), 0)
	assert_eq(_value(state, {"op": "ref", "path": "actor"}, event_context), 0)
	assert_eq(_value(state, {"op": "ref", "path": "foo"}, {"foo": "bar"}), "bar")
	assert_eq(_value(state, {"op": "ref", "path": "context.foo"}, {"foo": "bar"}), "bar")
	assert_false(
		_cond(state, {"op": "eq", "left": {"op": "ref", "path": "missing"}, "right": null}), "missing ref fails closed"
	)
	assert_false(_cond(state, {"op": "event_field", "field": "missing"}, event_context))
	assert_true(_cond(state, {"op": "card_kind", "target": 700, "kind": "unit"}, event_context))
	assert_true(_cond(state, {"op": "card_kind", "target": 700, "kind": "permanent"}, event_context))
	assert_false(_cond(state, {"op": "card_kind", "target": 700, "kind": "leader"}, event_context))
	assert_true(_cond(state, {"op": "card_kind", "target": 703, "kind": "leader"}, event_context))
	assert_true(_cond(state, {"op": "card_kind", "target": 703, "kind": "unit"}, event_context))
	assert_true(_cond(state, {"op": "card_kind", "target": "source", "kind": "unit"}, event_context))
	var subject_context := {"event_subject_instance_id": 702}
	assert_true(_cond(state, {"op": "card_kind", "target": "event_subject", "kind": "unit"}, subject_context))
	assert_false(_cond(state, {"op": "card_kind", "target": 999, "kind": "unit"}, event_context))
	assert_true(_cond(state, {"op": "has_status", "target": 700, "status": "pinned"}, event_context))
	assert_false(_cond(state, {"op": "has_status", "target": 702, "status": "pinned"}, event_context))
	assert_false(_cond(state, {"op": "has_status", "target": 700, "status": "marked"}, event_context))
	assert_true(_cond(state, {"op": "has_counter", "target": 700, "counter": "+1/+1", "n": 2}, event_context))
	assert_false(_cond(state, {"op": "has_counter", "target": 700, "counter": "+1/+1", "n": 3}, event_context))
	assert_true(
		_cond(state, {"op": "has_counter", "target": "defending_player", "counter": "debt", "n": 1}, event_context)
	)
	assert_false(
		_cond(state, {"op": "has_counter", "target": "defending_player", "counter": "debt", "n": 2}, event_context)
	)
	assert_true(_cond(state, {"op": "is_token", "target": 701}, event_context))
	assert_false(_cond(state, {"op": "is_token", "target": 700}, event_context))
	assert_false(_cond(state, {"op": "is_token", "target": "defending_player"}, event_context))
	assert_false(_cond(state, {"op": "is_token", "target": 999}, event_context))
	assert_false(_cond(state, {"op": "bogus"}, event_context))
	assert_false(_cond(state, {"no_op": true}, event_context))


func test_legacy_conditions_and_trigger_integration() -> void:
	var fixture := _fixture()
	var state = fixture["state"]
	var engine = fixture["engine"]
	assert_true(
		ExpressionEvaluatorScript.evaluate_legacy_condition(
			"destroyed_nontoken", "unit_destroyed", {"destroyed_token": false}, 700
		)
	)
	assert_false(
		ExpressionEvaluatorScript.evaluate_legacy_condition(
			"destroyed_nontoken", "unit_destroyed", {"destroyed_token": true}, 700
		)
	)
	assert_false(ExpressionEvaluatorScript.evaluate_legacy_condition("destroyed_nontoken", "unit_sacrificed", {}, 700))
	assert_true(
		_cond(
			state,
			"another_card",
			{"trigger_name": "unit_deployed", "source_instance_id": 700, "entered_instance_id": 999}
		)
	)
	assert_false(
		_cond(
			state,
			"another_card",
			{"trigger_name": "unit_deployed", "source_instance_id": 700, "entered_instance_id": 700}
		)
	)
	assert_false(_cond(state, "another_card", {"trigger_name": "unit_deployed", "source_instance_id": 700}))
	assert_true(_cond(state, "sacrificed_nontoken", {"trigger_name": "unit_sacrificed", "sacrificed_token": false}))
	assert_false(_cond(state, "sacrificed_nontoken", {"trigger_name": "unit_sacrificed", "sacrificed_token": true}))
	assert_false(_cond(state, "sacrificed_nontoken", {"trigger_name": "unit_destroyed"}))
	assert_false(_cond(state, "unknown_condition_id"))
	assert_true(
		TriggerSystemScript._condition_passes(
			"destroyed_nontoken", "unit_destroyed", {"destroyed_token": false}, 700, engine, 0
		)
	)
	assert_false(
		TriggerSystemScript._condition_passes(
			"destroyed_nontoken", "unit_destroyed", {"destroyed_token": true}, 700, engine, 0
		)
	)
	assert_true(
		TriggerSystemScript._condition_passes(
			"another_card", "unit_deployed", {"entered_instance_id": 999}, 700, engine, 0
		)
	)
	assert_false(TriggerSystemScript._condition_passes("unknown_condition", "unit_destroyed", {}, 700, engine, 0))


func test_hidden_zone_expressions_fail_closed_and_are_deterministic() -> void:
	var fixture := _fixture()
	var state = fixture["state"]
	var hidden_selector := {"controller": "opposing", "zone": "hand", "kinds": ["unit"]}
	var expr := {"op": "gte", "left": {"op": "count", "selector": hidden_selector}, "right": 0}
	var first := ExpressionEvaluatorScript.evaluate_result(state, 0, expr)
	var second := ExpressionEvaluatorScript.evaluate_result(state, 0, expr)
	assert_eq(first, second, "expression evaluation is deterministic")
	assert_false(bool(first.get("ok", true)))
	assert_eq(str(first.get("error", "")), "HIDDEN_ZONE")
	assert_false(ExpressionEvaluatorScript.evaluate_condition(state, 0, expr))
	assert_false(
		ExpressionEvaluatorScript.evaluate_condition(state, 0, {"op": "not", "arg": expr}),
		"negation of an invalid hidden-zone expression stays false"
	)
	var visible_expr := {
		"op": "eq",
		"left": {"op": "count", "selector": {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"]}},
		"right": 2
	}
	assert_true(ExpressionEvaluatorScript.evaluate_condition(state, 0, visible_expr))
