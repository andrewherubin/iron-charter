class_name LaunchKeywordProbesA
extends RefCounted
## RESET-18 runtime keyword probes (part A: Muster, Assess, Warrant, Command,
## Vigil, Breakthrough, Mobilize).

const S := preload("res://src/sim/launch_probe_support.gd")


static func _probe_muster(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_development(engine):
		return S._result(false, {"error": "SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "muster", 2, "probe_muster")
	var deploy := S._deploy_from_hand(engine, 0, runtime)
	if not bool(deploy.get("ok", false)):
		return S._result(false, {"error": "DEPLOY_FAILED"})
	var drain := S._drain(engine)
	if not bool(drain.get("ok", false)):
		return S._result(false, {"error": "DRAIN_FAILED"})
	var token_count := 0
	var ready_sick_ok := true
	for raw in engine.state.get_player(0)["zones"]["battlefield"]:
		var card: Dictionary = engine.state.card_instances[str(int(raw))]
		if bool(card.get("is_token", false)):
			token_count += 1
			if not bool(card.get("ready", false)) or not bool(card.get("summoning_sick", false)):
				ready_sick_ok = false
	var token_deployed := false
	for raw_event in S._events_of_type(drain.get("events", []), "unit_deployed"):
		var subject := int(S._payload(raw_event as Dictionary).get("subject", -1))
		if subject != int(deploy.get("instance_id", -1)):
			token_deployed = true
	if token_count != 2 or not ready_sick_ok or token_deployed:
		return S._result(false, {"error": "MUSTER_ETB_MISMATCH", "tokens": token_count})
	var process_result := _muster_process_case(runtime, token_defs)
	if not bool(process_result.get("ok", false)):
		return process_result
	return S._result(true, {"tokens": token_count, "ops": ["create_token"]})


static func _muster_process_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_development(engine2) else "SETUP_FAILED"
	var token_count2 := -1
	if error == "":
		var hand_id := S._add_hand(engine2, 0, runtime)
		var processed := S._submit(engine2, 0, "process_card", {"instance_id": hand_id, "resource_faction": "industry"})
		if not bool(processed.get("ok", false)):
			error = "PROCESS_FAILED"
	if error == "":
		token_count2 = 0
		for raw2 in engine2.state.get_player(0)["zones"]["battlefield"]:
			if bool(engine2.state.card_instances[str(int(raw2))].get("is_token", false)):
				token_count2 += 1
		if token_count2 != 0:
			error = "MUSTER_PROCESS_RETRIGGER"
	return S._result(error == "", {"error": error, "tokens": token_count2})


static func _probe_assess(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_combat(engine):
		return S._result(false, {"error": "COMBAT_SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "assess", 2, "probe_assess", "government")
	var attacker := S._spawn_battlefield(engine, 0, runtime, true, false)
	var blocker_runtime := S._plain_unit_runtime("probe_blocker", "military", 1, 3)
	S._spawn_battlefield(engine, 1, blocker_runtime, true, false)
	var attack := S._submit(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	if not bool(attack.get("ok", false)):
		return S._result(false, {"error": "ATTACK_FAILED"})
	var drain := S._drain(engine)
	if not bool(drain.get("ok", false)):
		return S._result(false, {"error": "DRAIN_FAILED"})
	var debt := DerivedState.get_player_counter(engine.state.get_player(1), "debt")
	if debt != 2:
		return S._result(false, {"error": "ASSESS_DEBT_MISMATCH", "debt": debt})
	var cap_result := _assess_cap_case(runtime, blocker_runtime, token_defs)
	if not bool(cap_result.get("ok", false)):
		return cap_result
	return S._result(true, {"debt": debt, "clamped": 3, "ops": ["add_counter"]})


static func _assess_cap_case(runtime: Dictionary, blocker_runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_combat(engine2) else "COMBAT_SETUP_FAILED"
	if error == "":
		var attacker2 := S._spawn_battlefield(engine2, 0, runtime, true, false)
		S._spawn_battlefield(engine2, 1, blocker_runtime, true, false)
		var player2: Dictionary = engine2.state.get_player(1)
		DerivedState.set_player_counter(player2, "debt", 3)
		var life_before := int(player2.get("life", 0))
		var attack2 := S._submit(
			engine2, 0, "declare_attackers", {"attackers": [{"instance_id": attacker2, "target_seat": 1}]}
		)
		if not bool(attack2.get("ok", false)):
			error = "ATTACK_FAILED"
		else:
			var drain2 := S._drain(engine2)
			if not bool(drain2.get("ok", false)):
				error = "DRAIN_FAILED"
			elif DerivedState.get_player_counter(player2, "debt") != 3 or int(player2.get("life", 0)) < life_before - 1:
				error = "ASSESS_CAP_MISMATCH"
	return S._result(error == "", {"error": error})


static func _probe_warrant(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_combat(engine):
		return S._result(false, {"error": "COMBAT_SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "warrant", 1, "probe_warrant", "government")
	var attacker := S._spawn_battlefield(engine, 0, runtime, true, false)
	var small_target := S._spawn_battlefield(
		engine, 1, S._plain_unit_runtime("probe_small", "military", 1, 1), true, false
	)
	var big_target := S._spawn_battlefield(engine, 1, S._plain_unit_runtime("probe_big", "military", 2, 2), true, false)
	var attack := S._submit(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	if not bool(attack.get("ok", false)):
		return S._result(false, {"error": "ATTACK_FAILED"})
	var drain := S._drain(engine)
	if not bool(drain.get("ok", false)):
		return S._result(false, {"error": "DRAIN_FAILED"})
	var small: Dictionary = engine.state.card_instances[str(small_target)]
	var big: Dictionary = engine.state.card_instances[str(big_target)]
	if not bool(small.get("pinned", false)) or bool(big.get("pinned", false)):
		return S._result(false, {"error": "WARRANT_PIN_TARGET_MISMATCH"})
	var skip_result := _warrant_skip_case(runtime, token_defs)
	if not bool(skip_result.get("ok", false)):
		return skip_result
	return S._result(true, {"pinned": small_target, "ops": ["add_status"]})


static func _warrant_skip_case(runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_combat(engine2) else "COMBAT_SETUP_FAILED"
	if error == "":
		var attacker2 := S._spawn_battlefield(engine2, 0, runtime, true, false)
		S._spawn_battlefield(engine2, 1, S._plain_unit_runtime("probe_big2", "military", 2, 2), true, false)
		var attack2 := S._submit(
			engine2, 0, "declare_attackers", {"attackers": [{"instance_id": attacker2, "target_seat": 1}]}
		)
		if not bool(attack2.get("ok", false)):
			error = "ATTACK_FAILED"
		elif not engine2.state.pending_decisions.is_empty():
			error = "WARRANT_AUTO_SKIP_FAILED"
	return S._result(error == "", {"error": error})


static func _probe_command(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_development(engine):
		return S._result(false, {"error": "SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "command", 2, "probe_command", "military")
	var p0: Dictionary = engine.state.get_player(0)
	var loop_error := _command_deploy_loop(engine, runtime, p0)
	if loop_error != "":
		return S._result(false, {"error": loop_error})
	if DerivedState.get_player_counter(p0, "command") != 5:
		return S._result(false, {"error": "COMMAND_CAP_MISMATCH"})
	S._spawn_token(engine, 0, "citizen_token", 1)
	if DerivedState.get_player_counter(p0, "command") != 5:
		return S._result(false, {"error": "COMMAND_TOKEN_TRIGGERED"})
	return S._result(true, {"command": 5, "ops": ["add_counter", "create_token"]})


static func _command_deploy_loop(engine, runtime: Dictionary, p0: Dictionary) -> String:
	var error := ""
	for i in range(3):
		if error != "":
			break
		var runtime_copy := runtime.duplicate(true)
		runtime_copy["card_id"] = "probe_command_%d" % i
		var deploy := S._deploy_from_hand(engine, 0, runtime_copy)
		if not bool(deploy.get("ok", false)):
			error = "DEPLOY_FAILED"
		else:
			var drain := S._drain(engine)
			if not bool(drain.get("ok", false)):
				error = "DRAIN_FAILED"
			elif i == 0 and DerivedState.get_player_counter(p0, "command") != 2:
				error = "COMMAND_GAIN_MISMATCH"
	return error


static func _probe_vigil(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_combat(engine):
		return S._result(false, {"error": "COMBAT_SETUP_FAILED"})
	var attacker := S._spawn_battlefield(
		engine, 0, S._plain_unit_runtime("probe_attacker", "industry", 3, 4), true, false
	)
	var blocker_runtime := S._keyword_card_runtime(keywords, "vigil", 2, "probe_vigil", "military", 1, 3)
	var blocker := S._spawn_battlefield(engine, 1, blocker_runtime, true, false)
	var attack := S._submit(
		engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
	)
	var block := S._submit(
		engine,
		1,
		"assign_blockers",
		{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": attacker}]}
	)
	if not bool(attack.get("ok", false)) or not bool(block.get("ok", false)):
		return S._result(false, {"error": "BLOCK_FAILED"})
	if int(engine.state.card_instances[str(attacker)].get("power", 3)) != 1:
		return S._result(false, {"error": "VIGIL_POWER_MISMATCH"})
	var resolve := S._submit(engine, 0, "resolve_combat", {})
	if not bool(resolve.get("ok", false)):
		return S._result(false, {"error": "RESOLVE_FAILED"})
	var defender_life := int(engine.state.get_player(1).get("life", 0))
	if defender_life != 24:
		return S._result(false, {"error": "VIGIL_DAMAGE_LEAKED", "life": defender_life})
	return S._result(true, {"power": 1, "ops": ["modify_stats"]})


static func _probe_breakthrough(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var attacker_runtime := S._keyword_card_runtime(keywords, "breakthrough", 2, "probe_bt", "military", 4, 4)
	var base_result := _breakthrough_base_case(attacker_runtime, token_defs)
	if not bool(base_result.get("ok", false)):
		return base_result
	var ward_result := _breakthrough_ward_case(attacker_runtime, token_defs)
	if not bool(ward_result.get("ok", false)):
		return ward_result
	return (
		S
		. _result(
			true,
			{
				"life_after": base_result.get("life_after", 0),
				"ward_life_after": ward_result.get("life_after", 0),
				"ops": ["breakthrough", "add_counter"],
			},
		)
	)


static func _breakthrough_base_case(attacker_runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	var error := "" if S._to_combat(engine) else "COMBAT_SETUP_FAILED"
	var life := -1
	if error == "":
		var attacker := S._spawn_battlefield(engine, 0, attacker_runtime, true, false)
		var blocker := S._spawn_battlefield(
			engine, 1, S._plain_unit_runtime("probe_bt_blocker", "industry", 2, 2), true, false
		)
		var attack := S._submit(
			engine, 0, "declare_attackers", {"attackers": [{"instance_id": attacker, "target_seat": 1}]}
		)
		if not bool(attack.get("ok", false)):
			error = "ATTACK_FAILED"
		elif not bool(
			(
				S
				. _submit(
					engine,
					1,
					"assign_blockers",
					{"assignments": [{"blocker_instance_id": blocker, "attacker_instance_id": attacker}]}
				)
				. get("ok", false)
			)
		):
			error = "BLOCK_FAILED"
		elif not bool(S._submit(engine, 0, "resolve_combat", {}).get("ok", false)):
			error = "RESOLVE_FAILED"
		else:
			life = int(engine.state.get_player(1).get("life", 0))
			if life != 22:
				error = "BREAKTHROUGH_PLAYER_DAMAGE_MISMATCH"
	return S._result(error == "", {"error": error, "life_after": life})


static func _breakthrough_ward_case(attacker_runtime: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine2 = S._new_engine(token_defs)
	var error := "" if S._to_combat(engine2) else "COMBAT_SETUP_FAILED"
	var life := -1
	if error == "":
		var attacker2 := S._spawn_battlefield(engine2, 0, attacker_runtime, true, false)
		var blocker2 := S._spawn_battlefield(
			engine2, 1, S._plain_unit_runtime("probe_bt_blocker2", "industry", 2, 2), true, false
		)
		EffectExecutor.apply_effect(
			engine2,
			1,
			{"op": "add_counter", "counter": "ward", "amount": 1, "target": {"scope": "self"}},
			{},
			[],
			{"seat": 1}
		)
		var attack2 := S._submit(
			engine2, 0, "declare_attackers", {"attackers": [{"instance_id": attacker2, "target_seat": 1}]}
		)
		if not bool(attack2.get("ok", false)):
			error = "ATTACK_FAILED"
		elif not bool(
			(
				S
				. _submit(
					engine2,
					1,
					"assign_blockers",
					{"assignments": [{"blocker_instance_id": blocker2, "attacker_instance_id": attacker2}]}
				)
				. get("ok", false)
			)
		):
			error = "BLOCK_FAILED"
		elif not bool(S._submit(engine2, 0, "resolve_combat", {}).get("ok", false)):
			error = "RESOLVE_FAILED"
		else:
			var p2: Dictionary = engine2.state.get_player(1)
			life = int(p2.get("life", 0))
			if life != 23 or DerivedState.get_player_counter(p2, "ward") != 0:
				error = "BREAKTHROUGH_WARD_MISMATCH"
	return S._result(error == "", {"error": error, "life_after": life})


static func _probe_mobilize(keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var engine = S._new_engine(token_defs)
	if not S._to_development(engine):
		return S._result(false, {"error": "SETUP_FAILED"})
	var runtime := S._keyword_card_runtime(keywords, "mobilize", 2, "probe_mobilize", "military", 1, 2)
	var unit := S._spawn_battlefield(engine, 0, runtime, true, false)
	var hand_card := S._plain_unit_runtime("probe_process_unit", "military", 1, 1)
	var hand_id := S._add_hand(engine, 0, hand_card)
	var processed := S._submit(engine, 0, "process_card", {"instance_id": hand_id, "resource_faction": "military"})
	var drain := S._drain(engine)
	if not bool(processed.get("ok", false)) or not bool(drain.get("ok", false)):
		return S._result(false, {"error": "PROCESS_FAILED"})
	if int(engine.state.card_instances[str(unit)].get("power", 1)) != 3:
		return S._result(false, {"error": "MOBILIZE_POWER_MISMATCH"})
	var tidy := S._end_phase(engine, 0)
	var tidy2 := S._end_phase(engine, 0)
	var tidy3 := S._end_phase(engine, 0)
	if not bool(tidy.get("ok", false)) or not bool(tidy2.get("ok", false)) or not bool(tidy3.get("ok", false)):
		return S._result(false, {"error": "EXPIRY_ADVANCE_FAILED"})
	if int(engine.state.card_instances[str(unit)].get("power", 3)) != 1:
		return S._result(false, {"error": "MOBILIZE_EXPIRY_MISMATCH"})
	return S._result(true, {"power_during_turn": 3, "power_after_expiry": 1, "ops": ["modify_stats"]})


static func has_keyword(keyword_id: String) -> bool:
	return keyword_id in ["muster", "assess", "warrant", "command", "vigil", "breakthrough", "mobilize"]


static func probe(keyword_id: String, keywords: Dictionary, token_defs: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if keyword_id == "muster":
		result = _probe_muster(keywords, token_defs)
	elif keyword_id == "assess":
		result = _probe_assess(keywords, token_defs)
	elif keyword_id == "warrant":
		result = _probe_warrant(keywords, token_defs)
	elif keyword_id == "command":
		result = _probe_command(keywords, token_defs)
	elif keyword_id == "vigil":
		result = _probe_vigil(keywords, token_defs)
	elif keyword_id == "breakthrough":
		result = _probe_breakthrough(keywords, token_defs)
	elif keyword_id == "mobilize":
		result = _probe_mobilize(keywords, token_defs)
	return result
