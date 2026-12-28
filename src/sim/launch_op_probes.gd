class_name LaunchOpProbes
extends RefCounted
## RESET-18 launch op coverage + token/Exert/Debt/Ward/Pin edge probes.

const S := preload("res://src/sim/launch_probe_support.gd")

const LAUNCH_OP_IDS: Array[String] = [
	"create_token",
	"modify_stats",
	"deal_damage",
	"lose_life",
	"gain_life",
	"draw_cards",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"exile",
	"move_from_processing",
	"add_counter",
	"remove_counter",
	"move_counter",
	"add_status",
	"breakthrough",
	"grant_capability",
]


static func _probe_launch_ops(token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var error := "" if S._to_development(engine) else "SETUP_FAILED"
	var p0: Dictionary = {}
	if error == "":
		S._add_deck_cards(engine, 0, 4)
		p0 = engine.state.get_player(0)
		error = _ops_draw_and_life(engine, p0)
	if error == "":
		error = _ops_units_and_counters(engine, p0)
	if error == "":
		error = _ops_zone_removal(engine, p0)
	if error == "":
		error = _ops_modify_stats(engine)
	if error == "":
		error = _ops_grant_capability(engine)
	return S._result(error == "", {"error": error, "ops": LaunchOpProbes.LAUNCH_OP_IDS.duplicate()})


static func _ops_draw_and_life(engine, p0: Dictionary) -> String:
	var error := ""
	var life_before := int(p0.get("life", 0))
	var draw_result := S._apply_effect(engine, 0, {"op": "draw_cards", "count": 1})
	if not bool((draw_result.get("result", {}) as Dictionary).get("ok", false)):
		error = "DRAW_FAILED"
	if error == "":
		var gain_result := S._apply_effect(engine, 0, {"op": "gain_life", "amount": 2})
		if (
			not bool((gain_result.get("result", {}) as Dictionary).get("ok", false))
			or int(p0.get("life", 0)) != life_before + 2
		):
			error = "GAIN_LIFE_FAILED"
	return error


static func _ops_units_and_counters(engine, _p0: Dictionary) -> String:
	var error := ""
	var unit_a := S._spawn_battlefield(engine, 0, S._plain_unit_runtime("probe_op_a", "industry", 2, 2), true, false)
	var unit_b := S._spawn_battlefield(engine, 0, S._plain_unit_runtime("probe_op_b", "industry", 2, 2), true, false)
	var damage_result := S._apply_effect(
		engine, 0, {"op": "deal_damage", "amount": 1, "target": {"scope": "any_unit"}}, {"instance_id": unit_a}
	)
	if (
		not bool((damage_result.get("result", {}) as Dictionary).get("ok", false))
		or int(engine.state.card_instances[str(unit_a)].get("damage", 0)) != 1
	):
		error = "DEAL_DAMAGE_FAILED"
	if error == "":
		var counter_add := S._apply_effect(
			engine,
			0,
			{"op": "add_counter", "counter": "+1/+1", "amount": 2, "target": {"scope": "friendly_unit"}},
			{"instance_id": unit_a}
		)
		if (
			not bool((counter_add.get("result", {}) as Dictionary).get("ok", false))
			or DerivedState.get_card_counter(engine.state.card_instances[str(unit_a)], "+1/+1") != 2
		):
			error = "ADD_COUNTER_FAILED"
	if error == "":
		S._apply_effect(
			engine,
			0,
			{"op": "remove_counter", "counter": "+1/+1", "amount": 1, "target": {"scope": "friendly_unit"}},
			{"instance_id": unit_a}
		)
		if DerivedState.get_card_counter(engine.state.card_instances[str(unit_a)], "+1/+1") != 1:
			error = "REMOVE_COUNTER_FAILED"
	if error == "":
		S._apply_effect(
			engine,
			0,
			{"op": "add_status", "status": "pinned", "target": {"scope": "friendly_unit"}},
			{"instance_id": unit_b}
		)
		if not DerivedState.has_status(engine.state.card_instances[str(unit_b)], "pinned"):
			error = "ADD_STATUS_FAILED"
	if error == "":
		var lose_result := S._apply_effect(
			engine, 0, {"op": "lose_life", "amount": 1, "target": {"scope": "any_opponent"}}, {"seat": 1}
		)
		if (
			not bool((lose_result.get("result", {}) as Dictionary).get("ok", false))
			or int(engine.state.get_player(1).get("life", 0)) != 23
		):
			error = "LOSE_LIFE_FAILED"
	if error == "":
		var moved_hand := S._apply_effect(
			engine, 0, {"op": "return_to_hand", "target": {"scope": "friendly_unit"}}, {"instance_id": unit_b}
		)
		if (
			not bool((moved_hand.get("result", {}) as Dictionary).get("ok", false))
			or not engine.state.get_player(0)["zones"]["hand"].has(unit_b)
		):
			error = "RETURN_TO_HAND_FAILED"
	return error


static func _ops_zone_removal(engine, p0: Dictionary) -> String:
	var error := ""
	var processed_id: int = engine._create_card_instance(
		0, S._plain_unit_runtime("probe_processed", "industry", 1, 1), "processing_zone"
	)
	p0["zones"]["processing_zone"].append(processed_id)
	var processed_card: Dictionary = engine.state.card_instances[str(processed_id)]
	processed_card["processed_faction"] = "industry"
	S._apply_effect(
		engine,
		0,
		{"op": "move_from_processing", "destination": "hand", "target": {"scope": "own_processed"}},
		{"instance_id": processed_id}
	)
	if not p0["zones"]["hand"].has(processed_id):
		error = "MOVE_FROM_PROCESSING_FAILED"
	if error == "":
		var exile_unit := S._spawn_battlefield(
			engine, 1, S._plain_unit_runtime("probe_exile", "military", 1, 1), true, false
		)
		S._apply_effect(engine, 0, {"op": "exile", "target": {"scope": "any_permanent"}}, {"instance_id": exile_unit})
		if engine.state.get_player(1)["zones"]["battlefield"].has(exile_unit):
			error = "EXILE_FAILED"
	if error == "":
		var destroy_unit := S._spawn_battlefield(
			engine, 1, S._plain_unit_runtime("probe_destroy", "military", 1, 1), true, false
		)
		S._apply_effect(
			engine, 0, {"op": "destroy_permanent", "target": {"scope": "any_unit"}}, {"instance_id": destroy_unit}
		)
		if engine.state.get_player(1)["zones"]["battlefield"].has(destroy_unit):
			error = "DESTROY_FAILED"
	if error == "":
		var sac_unit := S._spawn_battlefield(
			engine, 0, S._plain_unit_runtime("probe_sac", "industry", 1, 1), true, false
		)
		S._apply_effect(engine, 0, {"op": "sacrifice", "target": {"scope": "friendly_unit"}}, {"instance_id": sac_unit})
		if p0["zones"]["battlefield"].has(sac_unit):
			error = "SACRIFICE_FAILED"
	return error


static func _ops_modify_stats(engine) -> String:
	var error := ""
	var modifier_unit := S._spawn_battlefield(
		engine, 0, S._plain_unit_runtime("probe_mod", "industry", 1, 1), true, false
	)
	var modify_result := (
		S
		. _apply_effect(
			engine,
			0,
			{
				"op": "modify_stats",
				"power": 1,
				"toughness": 1,
				"duration": "until_end_of_turn",
				"target": {"scope": "friendly_unit"},
			},
			{"instance_id": modifier_unit}
		)
	)
	if not bool((modify_result.get("result", {}) as Dictionary).get("ok", false)):
		error = "MODIFY_STATS_FAILED"
	return error


static func _ops_grant_capability(engine) -> String:
	var error := ""
	var capability_unit := S._spawn_battlefield(
		engine, 0, S._plain_unit_runtime("probe_cap", "industry", 2, 2), true, false
	)
	var grant_result := (
		S
		. _apply_effect(
			engine,
			0,
			{
				"op": "grant_capability",
				"capability": "cannot_be_blocked",
				"duration": "until_end_of_turn",
				"target": {"scope": "friendly_unit"},
			},
			{"instance_id": capability_unit}
		)
	)
	if not bool((grant_result.get("result", {}) as Dictionary).get("ok", false)):
		return "GRANT_CAPABILITY_FAILED"
	var card: Dictionary = engine.state.card_instances.get(str(capability_unit), {})
	if not CapabilityRules.has_flag(card, "cannot_be_blocked"):
		return "GRANT_CAPABILITY_FAILED"
	return error


static func _probe_mechanics_edges(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var exert_result := _edges_exert_case(token_defs)
	var error := "" if bool(exert_result.get("ok", false)) else str(exert_result.get("error", "EXERT_MISMATCH"))
	var edge_result: Dictionary = {}
	if error == "":
		edge_result = _edges_tokens_ward_case(keywords, token_defs)
		if not bool(edge_result.get("ok", false)):
			error = str(edge_result.get("error", "EDGE_MISMATCH"))
	return (
		S
		. _result(
			error == "",
			{
				"error": error,
				"exert": error == "",
				"conscript_forced": error == "",
				"ward_bypass": error == "",
			},
		)
	)


static func _edges_exert_case(token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var error := "" if S._to_development(engine) else "SETUP_FAILED"
	if error == "":
		var ready_unit := S._spawn_battlefield(
			engine, 0, S._plain_unit_runtime("probe_ready", "industry", 1, 1), true, false
		)
		var pinned_unit := S._spawn_battlefield(
			engine, 0, S._plain_unit_runtime("probe_pinned", "industry", 1, 1), true, false
		)
		DerivedState.add_status(engine, engine.state.card_instances[str(pinned_unit)], "pinned", [], {})
		var sick_unit := S._spawn_battlefield(
			engine, 0, S._plain_unit_runtime("probe_sick", "industry", 1, 1), true, true
		)
		var committed_unit := S._spawn_battlefield(
			engine, 0, S._plain_unit_runtime("probe_committed", "industry", 1, 1), true, false
		)
		engine.state.card_instances[str(committed_unit)]["committed"] = true
		engine.state.card_instances[str(committed_unit)]["ready"] = false
		var commit_cost := [{"type": "commit", "target": "self"}]
		var commit_events: Array = []
		var ready_pay := CostManager.pay(engine, 0, commit_cost, {}, commit_events, {"source_instance_id": ready_unit})
		if not bool(ready_pay.get("ok", false)):
			error = "EXERT_READY_FAILED"
		elif not bool(engine.state.card_instances[str(ready_unit)].get("committed", false)):
			error = "EXERT_NOT_COMMITTED"
		elif S._events_of_type(commit_events, "unit_committed").is_empty():
			error = "EXERT_EVENT_MISSING"
		elif not bool(
			CostManager.pay(engine, 0, commit_cost, {}, [], {"source_instance_id": pinned_unit}).get("ok", false)
		):
			error = "EXERT_PINNED_REJECTED"
		elif bool(CostManager.pay(engine, 0, commit_cost, {}, [], {"source_instance_id": sick_unit}).get("ok", false)):
			error = "EXERT_SICK_ALLOWED"
		elif bool(
			CostManager.pay(engine, 0, commit_cost, {}, [], {"source_instance_id": committed_unit}).get("ok", false)
		):
			error = "EXERT_COMMITTED_ALLOWED"
	return S._result(error == "", {"error": error})


static func _edges_tokens_ward_case(_keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var error := "" if S._to_development(engine) else "SETUP_FAILED"
	if error == "":
		var tokens := S._spawn_token(engine, 0, "conscript_token", 1)
		if tokens.is_empty():
			error = "CONSCRIPT_CREATE_FAILED"
		else:
			var conscript: Dictionary = engine.state.card_instances[str(int(tokens[0]))]
			var caps := DerivedState.capabilities(conscript, 0)
			if not bool(caps.get("cannot_block", false)) or not bool(caps.get("must_attack", false)):
				error = "CONSCRIPT_FLAGS_MISMATCH"
			else:
				conscript["summoning_sick"] = false
				if not CombatActions.forced_attacker_ids(engine.state, 0).has(int(tokens[0])):
					error = "CONSCRIPT_NOT_FORCED"
	if error == "":
		var p1: Dictionary = engine.state.get_player(1)
		EffectExecutor.apply_effect(
			engine,
			0,
			{"op": "add_counter", "counter": "ward", "amount": 2, "target": {"scope": "any_opponent"}},
			{},
			[],
			{"seat": 1}
		)
		EffectExecutor.apply_effect(
			engine, 0, {"op": "deal_damage", "amount": 3, "target": {"scope": "any_opponent"}}, {}, [], {"seat": 1}
		)
		EffectExecutor.apply_effect(
			engine, 0, {"op": "lose_life", "amount": 1, "target": {"scope": "any_opponent"}}, {}, [], {"seat": 1}
		)
		if int(p1.get("life", 0)) != 22 or DerivedState.get_player_counter(p1, "ward") != 0:
			error = "WARD_EDGE_MISMATCH"
	return S._result(error == "", {"error": error})
