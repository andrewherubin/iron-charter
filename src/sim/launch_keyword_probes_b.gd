class_name LaunchKeywordProbesB
extends RefCounted
## RESET-18 runtime keyword probes (part B: Assemble, Refit, Collect, Buyout,
## Extort, Fallback).

const S := preload("res://src/sim/launch_probe_support.gd")


static func _probe_assemble(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var runtime := S._keyword_card_runtime(keywords, "assemble", 1, "probe_assemble", "industry", 1, 1)
	var unit := S._spawn_battlefield(engine, 0, runtime, true, false)
	var round := S._pass_round_to_next_own_turn(engine, 0, true)
	if not bool(round.get("ok", false)):
		return S._result(
			false, {"error": "ROUND_FAILED:%s" % str(round.get("error", "")), "events": round.get("events", [])}
		)
	var card: Dictionary = engine.state.card_instances[str(unit)]
	var tokens := 0
	for raw in engine.state.get_player(0)["zones"]["battlefield"]:
		if bool(engine.state.card_instances[str(int(raw))].get("is_token", false)):
			tokens += 1
	if tokens != 1 or not bool(card.get("committed", false)):
		return S._result(false, {"error": "ASSEMBLE_PAY_MISMATCH", "tokens": tokens})
	var exert_reason := false
	for raw_event in S._events_of_type(round.get("events", []), "unit_committed"):
		var ctx: Dictionary = S._payload(raw_event as Dictionary).get("context", {})
		if str(ctx.get("reason", "")) == "exert":
			exert_reason = true
	if not exert_reason:
		return S._result(false, {"error": "ASSEMBLE_EXERT_EVENT_MISSING"})
	var decline_result := _assemble_decline_case(keywords, token_defs)
	if not bool(decline_result.get("ok", false)):
		return decline_result
	return (
		S
		. _result(
			true,
			{
				"tokens": tokens,
				"declined_tokens": decline_result.get("tokens", 0),
				"ops": ["create_token"],
			},
		)
	)


static func _assemble_decline_case(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var runtime2 := S._keyword_card_runtime(keywords, "assemble", 2, "probe_assemble2", "industry", 1, 1)
	var unit2 := S._spawn_battlefield(engine2, 0, runtime2, true, false)
	var round2 := S._pass_round_to_next_own_turn(engine2, 0, false)
	var error := "" if bool(round2.get("ok", false)) else "ROUND_FAILED"
	var tokens2 := 0
	if error == "":
		for raw2 in engine2.state.get_player(0)["zones"]["battlefield"]:
			if bool(engine2.state.card_instances[str(int(raw2))].get("is_token", false)):
				tokens2 += 1
		var card2: Dictionary = engine2.state.card_instances[str(unit2)]
		if tokens2 != 0 or not bool(card2.get("ready", false)) or bool(card2.get("committed", false)):
			error = "ASSEMBLE_DECLINE_MISMATCH"
	return S._result(error == "", {"error": error, "tokens": tokens2})


static func _probe_refit(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_development(engine):
		return S._result(false, {"error": "SETUP_FAILED"})
	var donor := S._spawn_battlefield(engine, 0, S._plain_unit_runtime("probe_donor", "industry", 1, 1), true, false)
	EffectExecutor.apply_effect(
		engine,
		0,
		{"op": "add_counter", "counter": "+1/+1", "amount": 2, "target": {"scope": "friendly_unit"}},
		{},
		[],
		{"instance_id": donor}
	)
	StatEffects.recompute(engine)
	var runtime := S._keyword_card_runtime(keywords, "refit", 1, "probe_refit", "industry", 2, 2)
	var deploy := S._deploy_from_hand(engine, 0, runtime)
	if not bool(deploy.get("ok", false)):
		return S._result(false, {"error": "DEPLOY_FAILED"})
	var drain := S._drain(engine, true, donor)
	if not bool(drain.get("ok", false)):
		return S._result(false, {"error": "DRAIN_FAILED:%s" % str(drain.get("error", ""))})
	var self_id := int(deploy.get("instance_id", -1))
	var self_card: Dictionary = engine.state.card_instances[str(self_id)]
	var donor_card: Dictionary = engine.state.card_instances[str(donor)]
	var moved := S._events_of_type(drain.get("events", []), "counter_moved")
	var added := S._events_of_type(drain.get("events", []), "counter_added")
	if (
		DerivedState.get_card_counter(self_card, "+1/+1") != 1
		or DerivedState.get_card_counter(donor_card, "+1/+1") != 1
	):
		return S._result(false, {"error": "REFIT_MOVE_MISMATCH"})
	if moved.is_empty() or not added.is_empty():
		return S._result(false, {"error": "REFIT_EVENT_MISMATCH"})
	return S._result(
		true, {"self_counters": 1, "donor_counters": 1, "ops": ["move_counter", "add_counter", "modify_stats"]}
	)


static func _probe_collect(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_combat(engine):
		return S._result(false, {"error": "COMBAT_SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "collect", 2, "probe_collect", "commerce", 1, 3)
	var attacker := S._spawn_battlefield(engine, 0, runtime, true, false)
	DerivedState.set_player_counter(engine.state.get_player(1), "debt", 1)
	var attack := S._submit(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	if not bool(attack.get("ok", false)):
		return S._result(false, {"error": "ATTACK_FAILED"})
	var drain := S._drain(engine)
	if not bool(drain.get("ok", false)):
		return S._result(false, {"error": "DRAIN_FAILED"})
	if int(engine.state.card_instances[str(attacker)].get("power", 1)) != 3:
		return S._result(false, {"error": "COLLECT_POWER_MISMATCH"})
	var no_debt := _collect_no_debt_case(runtime, token_defs)
	if not bool(no_debt.get("ok", false)):
		return no_debt
	return S._result(true, {"power_with_debt": 3, "power_without_debt": 1, "ops": ["modify_stats"]})


static func _collect_no_debt_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_combat(engine2) else "COMBAT_SETUP_FAILED"
	if error == "":
		var attacker2 := S._spawn_battlefield(engine2, 0, runtime, true, false)
		var attack2 := S._submit(
			engine2, 0, "declare_attackers", {"attackers": [{"instance_id": attacker2, "target_seat": 1}]}
		)
		if not bool(attack2.get("ok", false)):
			error = "ATTACK_FAILED"
		else:
			var drain2 := S._drain(engine2)
			if not bool(drain2.get("ok", false)):
				error = "DRAIN_FAILED"
			elif int(engine2.state.card_instances[str(attacker2)].get("power", 1)) != 1:
				error = "COLLECT_NO_DEBT_MISMATCH"
	return S._result(error == "", {"error": error})


static func _probe_buyout(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var runtime := S._keyword_card_runtime(keywords, "buyout", 1, "probe_buyout", "commerce", 2, 2)
	var pay_result := _buyout_pay_case(runtime, token_defs)
	if not bool(pay_result.get("ok", false)):
		return pay_result
	var skip_result := _buyout_skip_case(runtime, token_defs)
	if not bool(skip_result.get("ok", false)):
		return skip_result
	return (
		S
		. _result(
			true,
			{
				"counters": 1,
				"sacrificed": pay_result.get("sacrificed", -1),
				"ops": ["add_counter", "sacrifice"],
			},
		)
	)


static func _buyout_pay_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var error := "" if S._to_development(engine) else "SETUP_FAILED"
	var token_id := -1
	var events: Array = []
	if error == "":
		var token_ids := S._spawn_token(engine, 0, "citizen_token", 1)
		if token_ids.is_empty():
			error = "TOKEN_SETUP_FAILED"
		else:
			token_id = int(token_ids[0])
	if error == "":
		var deploy := S._deploy_from_hand(engine, 0, runtime)
		if not bool(deploy.get("ok", false)):
			error = "DEPLOY_FAILED"
		else:
			var drain := S._drain(engine, true, token_id)
			events = drain.get("events", [])
			if not bool(drain.get("ok", false)):
				error = "DRAIN_FAILED"
			else:
				var self_card: Dictionary = engine.state.card_instances[str(int(deploy.get("instance_id", -1)))]
				if (
					DerivedState.get_card_counter(self_card, "+1/+1") != 1
					or engine.state.card_instances.has(str(token_id))
					or S._events_of_type(events, "unit_sacrificed").is_empty()
				):
					error = "BUYOUT_PAY_MISMATCH"
	return S._result(error == "", {"error": error, "sacrificed": token_id})


static func _buyout_skip_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_development(engine2) else "SETUP_FAILED"
	if error == "":
		var deploy2 := S._deploy_from_hand(engine2, 0, runtime)
		if not bool(deploy2.get("ok", false)):
			error = "DEPLOY_FAILED"
		elif not engine2.state.pending_decisions.is_empty():
			error = "BUYOUT_PROMPT_WITHOUT_SACRIFICE"
	return S._result(error == "", {"error": error})


static func _probe_extort(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_combat(engine):
		return S._result(false, {"error": "COMBAT_SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "extort", 2, "probe_extort", "underworld", 1, 2)
	var attacker := S._spawn_battlefield(engine, 0, runtime, true, false)
	DerivedState.set_player_counter(engine.state.get_player(0), "leverage", 5)
	var attack := S._submit(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	if not bool(attack.get("ok", false)):
		return S._result(false, {"error": "ATTACK_FAILED"})
	var drain := S._drain(engine)
	if not bool(drain.get("ok", false)):
		return S._result(false, {"error": "DRAIN_FAILED"})
	if DerivedState.get_player_counter(engine.state.get_player(0), "leverage") != 6:
		return S._result(false, {"error": "EXTORT_CAP_MISMATCH"})
	return S._result(true, {"leverage": 6, "ops": ["add_counter"]})


static func _probe_fallback(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var runtime := S._keyword_card_runtime(keywords, "fallback", 1, "probe_fallback", "underworld", 1, 1)
	var destroy_result := _fallback_destroy_case(runtime, token_defs)
	if not bool(destroy_result.get("ok", false)):
		return destroy_result
	var sac_result := _fallback_sacrifice_case(runtime, token_defs)
	if not bool(sac_result.get("ok", false)):
		return sac_result
	return (
		S
		. _result(
			true,
			{"tokens": destroy_result.get("tokens", 0), "ops": ["create_token", "destroy_permanent", "sacrifice"]},
		)
	)


static func _fallback_destroy_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var error := "" if S._to_development(engine) else "SETUP_FAILED"
	var tokens := 0
	if error == "":
		var unit := S._spawn_battlefield(engine, 0, runtime, true, false)
		var destroyed := S._apply_effect(
			engine, 0, {"op": "destroy_permanent", "target": {"scope": "any_unit"}}, {"instance_id": unit}
		)
		var drain := S._drain(engine)
		if not bool(drain.get("ok", false)):
			error = "DRAIN_FAILED"
		else:
			var events: Array = []
			events.append_array(destroyed.get("events", []))
			events.append_array(drain.get("events", []))
			for raw in engine.state.get_player(0)["zones"]["battlefield"]:
				if bool(engine.state.card_instances[str(int(raw))].get("is_token", false)):
					tokens += 1
			if (
				tokens != 1
				or not engine.state.get_player(0)["zones"]["graveyard"].has(unit)
				or S._events_of_type(events, "unit_destroyed").is_empty()
			):
				error = "FALLBACK_DESTROY_MISMATCH"
	return S._result(error == "", {"error": error, "tokens": tokens})


static func _fallback_sacrifice_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_development(engine2) else "SETUP_FAILED"
	var tokens2 := 0
	if error == "":
		var unit2 := S._spawn_battlefield(engine2, 0, runtime, true, false)
		S._apply_effect(engine2, 0, {"op": "sacrifice", "target": {"scope": "friendly_unit"}}, {"instance_id": unit2})
		var drain2 := S._drain(engine2)
		if not bool(drain2.get("ok", false)):
			error = "DRAIN_FAILED"
		else:
			for raw2 in engine2.state.get_player(0)["zones"]["battlefield"]:
				if bool(engine2.state.card_instances[str(int(raw2))].get("is_token", false)):
					tokens2 += 1
			if tokens2 != 0:
				error = "FALLBACK_TRIGGERED_ON_SACRIFICE"
	return S._result(error == "", {"error": error, "tokens": tokens2})


static func has_keyword(keyword_id: String) -> bool:
	return keyword_id in ["assemble", "refit", "collect", "buyout", "extort", "fallback"]


static func probe(keyword_id: String, keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if keyword_id == "assemble":
		result = _probe_assemble(keywords, token_defs)
	elif keyword_id == "refit":
		result = _probe_refit(keywords, token_defs)
	elif keyword_id == "collect":
		result = _probe_collect(keywords, token_defs)
	elif keyword_id == "buyout":
		result = _probe_buyout(keywords, token_defs)
	elif keyword_id == "extort":
		result = _probe_extort(keywords, token_defs)
	elif keyword_id == "fallback":
		result = _probe_fallback(keywords, token_defs)
	return result
