class_name SliceDrills
extends RefCounted
## RESET-31 deterministic scripted legal-action drills over the TEST/DEV-ONLY
## slice proxy fixture. These complement seeded heuristic-bot smoke where the
## baseline bot policy declines optional Exert or rarely reaches specific
## sequences: they play real proxy-deck matches through the validated action
## protocol (legal actions only, deterministic decisions) so every slice entry
## and launch mechanic can be exercised in actual match play.

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")
const SliceCoverageScript = preload("res://src/sim/slice_coverage.gd")
const SliceChecksScript = preload("res://src/sim/slice_checks.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const DerivedStateScript = preload("res://src/core/derived_state.gd")


static func run(content: Dictionary, coverage: Dictionary, hidden: Dictionary) -> Dictionary:
	var results: Array = []
	var errors: Array = []
	var industry := _run_industry_drill(content, coverage, hidden, errors)
	results.append(industry)
	var military := _run_military_drill(content, coverage, hidden, errors)
	results.append(military)
	var ok := errors.is_empty() and bool(industry.get("ok", false)) and bool(military.get("ok", false))
	return {"ok": ok, "error": "" if ok else "SLICE_DRILL_FAILED", "drills": results, "errors": errors}


static func _run_industry_drill(
	content: Dictionary, coverage: Dictionary, hidden: Dictionary, errors: Array
) -> Dictionary:
	return _run_drill(
		"industry-exert-refit", 51001, "industry", "government", "industry", content, coverage, hidden, errors
	)


static func _run_military_drill(
	content: Dictionary, coverage: Dictionary, hidden: Dictionary, errors: Array
) -> Dictionary:
	return _run_drill(
		"military-command-field-discipline",
		52001,
		"military",
		"government",
		"military",
		content,
		coverage,
		hidden,
		errors
	)


static func _run_drill(
	id: String,
	seed_value: int,
	drill_faction: String,
	opponent_faction: String,
	strategy: String,
	content: Dictionary,
	coverage: Dictionary,
	hidden: Dictionary,
	errors: Array
) -> Dictionary:
	var drill_spec := {"faction": drill_faction, "name": "Drill"}
	if strategy == "industry":
		drill_spec["leader"] = "ind_l_foreman_kessler"
	elif strategy == "military":
		drill_spec["doctrine"] = "mil_d_field_discipline"
	var built: Dictionary = (
		SliceProxyScript
		. build_match_config(
			[
				drill_spec,
				{"faction": opponent_faction, "name": "Opponent"},
			],
			seed_value,
			0,
			content
		)
	)
	if not bool(built.get("ok", false)):
		var setup_error := str(built.get("error", "DRILL_SETUP_FAILED"))
		errors.append({"drill": id, "kind": "setup", "error": setup_error})
		return {"id": id, "ok": false, "error": setup_error}
	var engine = GameEngineScript.create_match(built["config"])
	var start := engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "start_match", "payload": {}}
	)
	if not bool(start.get("ok", false)):
		var start_error := str(start.get("error", "DRILL_START_FAILED"))
		errors.append({"drill": id, "kind": "start_match", "error": start_error})
		return {"id": id, "ok": false, "error": start_error}
	var actions_taken := 1
	var max_actions := 500
	var loop_error := ""
	var stop_reason := ""
	var local_leaks: Array = []
	var decision_prompts: Dictionary = {}
	var log_start := int(engine.event_log.size())
	while not engine.state.game_over and actions_taken < max_actions:
		if _drill_goal_met(strategy, engine, log_start):
			stop_reason = "goal_met"
			break
		var leaks: Array = SliceChecksScript.hidden_info_leaks(engine)
		for leak in leaks:
			(local_leaks).append(str(leak))
			(hidden["leaks"] as Array).append({"drill": id, "action": actions_taken, "detail": str(leak)})
		hidden["views_checked"] = int(hidden["views_checked"]) + engine.state.players.size()
		if not engine.state.pending_decisions.is_empty() or not engine.state.pending_decision.is_empty():
			hidden["pending_views_checked"] = int(hidden["pending_views_checked"]) + engine.state.players.size()
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			loop_error = "NO_LEGAL_ACTIONS"
			break
		var seat := _decision_seat(engine)
		var candidates := _filtered_actions(legal, seat)
		if candidates.is_empty():
			loop_error = "NO_CANDIDATE_ACTION"
			break
		var active_decision: Dictionary = _active_decision(engine)
		var prompt_key := ""
		if not active_decision.is_empty():
			prompt_key = "%s:%s" % [str(active_decision.get("kind", "")), str(active_decision.get("prompt", ""))]
		elif not engine.state.pending_decision.is_empty():
			prompt_key = "legacy:%s" % str(engine.state.pending_decision.get("type", ""))
		if prompt_key != "":
			decision_prompts[prompt_key] = int(decision_prompts.get(prompt_key, 0)) + 1
		var chosen := _choose_action(engine, seat, candidates, strategy)
		if chosen.is_empty():
			loop_error = "NO_SCRIPTED_ACTION"
			break
		var action: Dictionary = chosen.duplicate(true)
		action["action_id"] = int(engine.state.next_action_id)
		var submit: Dictionary = engine.submit_action(action)
		if not bool(submit.get("ok", false)):
			loop_error = "ACTION_REJECTED:%s:%s" % [str(action.get("type", "")), str(submit.get("error", ""))]
			break
		actions_taken += 1
		if actions_taken > 500:
			loop_error = "MAX_ACTIONS"
			break
	if stop_reason == "" and loop_error == "":
		stop_reason = (
			"game_over"
			if bool(engine.state.game_over)
			else ("goal_met" if _drill_goal_met(strategy, engine, log_start) else "not_reached")
		)
	if loop_error != "":
		errors.append({"drill": id, "kind": loop_error, "actions": actions_taken})
	SliceCoverageScript.analyze_events(engine, SliceCoverageScript.ability_keyword_map(content), coverage)
	var goal_met := _drill_goal_met(strategy, engine, log_start)
	var ok := goal_met and loop_error == ""
	var drill_counts := _drill_event_counts(engine, log_start)
	return {
		"id": id,
		"ok": ok,
		"strategy": strategy,
		"seed": seed_value,
		"factions": [drill_faction, opponent_faction],
		"stop_reason": stop_reason,
		"actions": actions_taken,
		"turn_number": int(engine.state.turn_number),
		"state_hash": engine.state.state_hash(),
		"goal_met": goal_met,
		"loop_error": loop_error,
		"hidden_info_leaks": local_leaks,
		"observed": drill_counts,
		"decision_prompts": decision_prompts,
	}


static func _drill_goal_met(strategy: String, engine, log_start: int) -> bool:
	var exert := false
	var moved := false
	var doctrine_triggered := false
	var command_gained := false
	for raw in engine.event_log.slice(log_start):
		if not (raw is Dictionary):
			continue
		var ev: Dictionary = raw
		var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
		var ctx: Dictionary = payload.get("context", {}) if payload.get("context", {}) is Dictionary else {}
		var etype := str(ev.get("type", ""))
		if etype == "unit_committed" and str(ctx.get("reason", payload.get("reason", ""))) == "exert":
			exert = true
		elif etype == "counter_moved":
			moved = true
		elif etype == "ability_trigger_resolved":
			if (
				str(payload.get("source_kind", "")) == "doctrine"
				and str(payload.get("doctrine_id", payload.get("card_id", ""))) == "mil_d_field_discipline"
			):
				doctrine_triggered = true
		elif etype == "counter_added":
			if (
				str(ctx.get("counter_id", payload.get("counter_id", ""))) == "command"
				and str(ctx.get("target_kind", payload.get("target_kind", ""))) == "player"
			):
				command_gained = true
	if strategy == "industry":
		return exert and moved
	return doctrine_triggered and command_gained


static func _drill_event_counts(engine, log_start: int) -> Dictionary:
	var counts := {
		"unit_committed_exert": 0,
		"counter_moved": 0,
		"doctrine_triggered_field_discipline": 0,
		"command_gained_counter": 0,
		"counter_added_plus_one": 0,
		"token_created": 0,
	}
	for raw in engine.event_log.slice(log_start):
		if not (raw is Dictionary):
			continue
		var ev: Dictionary = raw
		var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
		var ctx: Dictionary = payload.get("context", {}) if payload.get("context", {}) is Dictionary else {}
		var etype := str(ev.get("type", ""))
		match etype:
			"unit_committed":
				if str(ctx.get("reason", payload.get("reason", ""))) == "exert":
					counts["unit_committed_exert"] = int(counts["unit_committed_exert"]) + 1
			"counter_moved":
				counts["counter_moved"] = int(counts["counter_moved"]) + 1
			"ability_trigger_resolved":
				if (
					str(payload.get("source_kind", "")) == "doctrine"
					and str(payload.get("doctrine_id", payload.get("card_id", ""))) == "mil_d_field_discipline"
				):
					counts["doctrine_triggered_field_discipline"] = (
						int(counts["doctrine_triggered_field_discipline"]) + 1
					)
			"counter_added":
				if (
					str(ctx.get("counter_id", payload.get("counter_id", ""))) == "command"
					and str(ctx.get("target_kind", payload.get("target_kind", ""))) == "player"
				):
					counts["command_gained_counter"] = int(counts["command_gained_counter"]) + 1
				if (
					str(ctx.get("counter_id", payload.get("counter_id", ""))) == "+1/+1"
					and str(ctx.get("target_kind", payload.get("target_kind", ""))) == "card"
				):
					counts["counter_added_plus_one"] = int(counts["counter_added_plus_one"]) + 1
			"token_created":
				counts["token_created"] = int(counts["token_created"]) + 1
	return counts


static func _choose_action(engine, seat: int, candidates: Array, strategy: String) -> Dictionary:
	var decision = _active_decision(engine)
	var pending: Dictionary = engine.state.pending_decision
	var phase := int(engine.state.phase)
	var chosen: Dictionary = {}
	if decision is Dictionary and not (decision as Dictionary).is_empty():
		chosen = _choose_decision_action(engine, candidates, decision)
	elif not pending.is_empty():
		chosen = _choose_legacy_pending(candidates, pending)
	elif strategy == "military" and phase == GameState.Phase.COMBAT:
		if seat == 1 and _has_type(candidates, "declare_attackers"):
			chosen = _first_of_type(candidates, ["declare_attackers"])
		elif _has_type(candidates, "resolve_combat"):
			chosen = _first_of_type(candidates, ["resolve_combat"])
		else:
			chosen = _passive_action(candidates)
	elif strategy == "military" and GameState._is_development_phase(phase) and seat == 1:
		chosen = _choose_opponent_development(candidates)
	elif seat != 0 or phase == 4 or not GameState._is_development_phase(phase):
		chosen = _passive_action(candidates)
	elif strategy == "industry":
		chosen = _choose_industry_development(engine, candidates)
	else:
		chosen = _choose_military_development(engine, candidates)
	return chosen


static func _choose_opponent_development(candidates: Array) -> Dictionary:
	if _has_type(candidates, "deploy_unit"):
		return _first_of_type(candidates, ["deploy_unit"])
	var processed := _first_of_type(candidates, ["process_card"])
	if not processed.is_empty():
		return processed
	if _has_type(candidates, "deploy_leader"):
		return _first_of_type(candidates, ["deploy_leader"])
	if _has_type(candidates, "end_phase"):
		return _first_of_type(candidates, ["end_phase"])
	return candidates[0] if not candidates.is_empty() else {}


static func _passive_action(candidates: Array) -> Dictionary:
	if _has_type(candidates, "end_phase"):
		return _first_of_type(candidates, ["end_phase"])
	return candidates[0] if not candidates.is_empty() else {}


static func _choose_industry_development(engine, candidates: Array) -> Dictionary:
	if _has_type(candidates, "deploy_leader"):
		return _first_of_type(candidates, ["deploy_leader"])
	var crew := _find_deploy_card(engine, candidates, "deploy_unit", "ind_u_line_crew")
	if not crew.is_empty():
		return crew
	var activate := _find_foreman_activation(engine, candidates)
	if not activate.is_empty():
		return activate
	var processed := _find_process_filler(engine, candidates)
	if not processed.is_empty():
		return processed
	return _first_of_type(candidates, ["end_phase"]) if _has_type(candidates, "end_phase") else candidates[0]


static func _choose_military_development(engine, candidates: Array) -> Dictionary:
	for wanted in ["mil_u_checkpoint_guard", "mil_u_rampart_captain", "mil_u_breach_column", "mil_u_standard_bearer"]:
		var source := _find_deploy_card(engine, candidates, "deploy_unit", wanted)
		if not source.is_empty():
			return source
	for raw in candidates:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "deploy_unit":
			continue
		var iid := int((action.get("payload", {}) as Dictionary).get("instance_id", -1))
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if str(card.get("card_id", "")) == "mil_u_field_adjutant":
			continue
		return action
	var processed := _find_process_filler(engine, candidates)
	if not processed.is_empty():
		return processed
	return _first_of_type(candidates, ["end_phase"]) if _has_type(candidates, "end_phase") else candidates[0]


static func _find_process_filler(_engine, candidates: Array) -> Dictionary:
	return _first_of_type(candidates, ["process_card"])


static func _find_deploy_card(engine, candidates: Array, action_type: String, wanted_card_id: String) -> Dictionary:
	var hand_cards: Dictionary = _hand_card_map(engine, 0)
	for raw in candidates:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != action_type:
			continue
		var iid := int((action.get("payload", {}) as Dictionary).get("instance_id", -1))
		if str(hand_cards.get(str(iid), "")) == wanted_card_id:
			return action
	return {}


static func _find_foreman_activation(engine, candidates: Array) -> Dictionary:
	var battlefield_ids: Dictionary = _battlefield_card_map(engine, 0)
	var leader_id := int((engine.state.get_player(0).get("leader", {}) as Dictionary).get("instance_id", -1))
	for raw in candidates:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "activate_ability":
			continue
		var payload: Dictionary = action.get("payload", {}) if action.get("payload", {}) is Dictionary else {}
		if int(payload.get("instance_id", -1)) != leader_id:
			continue
		var targets = payload.get("targets", [])
		if not (targets is Array) or (targets as Array).is_empty():
			return action
		for raw_target in targets as Array:
			if raw_target is Dictionary:
				var tid := int((raw_target as Dictionary).get("instance_id", -1))
				if str(battlefield_ids.get(str(tid), "")) == "ind_u_line_crew":
					return action
	return {}


static func _active_decision(engine) -> Dictionary:
	var raw = engine.state.pending_decisions
	if raw is Array and not (raw as Array).is_empty() and (raw as Array)[0] is Dictionary:
		return (raw as Array)[0]
	return {}


static func _choose_decision_action(engine, candidates: Array, decision: Dictionary) -> Dictionary:
	var kind := str(decision.get("kind", ""))
	var chosen_response: Dictionary = {}
	if kind == "pay_cost":
		for raw in candidates:
			var resp: Dictionary = _response_of(raw)
			if bool(resp.get("pay", false)):
				chosen_response = resp
				break
		if chosen_response.is_empty():
			chosen_response = {"pay": false}
	elif kind == "confirm":
		chosen_response = {"accepted": true}
	elif kind == "choose_cards":
		for raw in candidates:
			var resp2: Dictionary = _response_of(raw)
			var ids = resp2.get("instance_ids", [])
			if ids is Array and not (ids as Array).is_empty() and _selection_has_counter(engine, ids as Array):
				chosen_response = resp2
				break
		if chosen_response.is_empty():
			for raw in candidates:
				var resp2b: Dictionary = _response_of(raw)
				var ids2 = resp2b.get("instance_ids", [])
				if ids2 is Array and not (ids2 as Array).is_empty():
					chosen_response = resp2b
					break
		if chosen_response.is_empty():
			chosen_response = {"instance_ids": []}
	elif kind == "choose_targets":
		for raw in candidates:
			var resp3: Dictionary = _response_of(raw)
			var targets = resp3.get("targets", [])
			if targets is Array and not (targets as Array).is_empty():
				chosen_response = resp3
				break
		if chosen_response.is_empty():
			chosen_response = {"targets": []}
	elif kind == "choose_mode":
		for raw in candidates:
			chosen_response = _response_of(raw)
			break
	elif kind == "order_items":
		for raw in candidates:
			var resp4: Dictionary = _response_of(raw)
			if resp4.has("order"):
				chosen_response = resp4
				break
	if chosen_response.is_empty():
		return candidates[0] if not candidates.is_empty() else {}
	var wanted := JSON.stringify(chosen_response)
	for raw2 in candidates:
		var resp5: Dictionary = _response_of(raw2)
		if JSON.stringify(resp5) == wanted:
			return raw2
	return candidates[0] if not candidates.is_empty() else {}


static func _selection_has_counter(engine, instance_ids: Array) -> bool:
	for raw in instance_ids:
		var card: Dictionary = engine.state.card_instances.get(str(int(raw)), {})
		if DerivedStateScript.get_card_counter(card, "+1/+1") > 0:
			return true
	return false


static func _response_of(action_raw: Variant) -> Dictionary:
	if not (action_raw is Dictionary):
		return {}
	var payload_raw = (action_raw as Dictionary).get("payload", {})
	if not (payload_raw is Dictionary):
		return {}
	var response_raw = (payload_raw as Dictionary).get("response", {})
	return response_raw if response_raw is Dictionary else {}


static func _choose_legacy_pending(candidates: Array, pending: Dictionary) -> Dictionary:
	var pending_type := str(pending.get("type", ""))
	if pending_type == "trigger_order":
		var order := _first_of_type(candidates, ["order_triggers"])
		return order if not order.is_empty() else candidates[0]
	if pending_type == "ability_trigger" or pending_type == "operation_trigger":
		var resolve := _first_of_type(candidates, ["resolve_trigger", "resolve_operation"])
		return resolve if not resolve.is_empty() else candidates[0]
	if pending_type == "combat":
		var step := str(pending.get("step", ""))
		if step == "blocks" and _has_type(candidates, "assign_blockers"):
			return _first_of_type(candidates, ["assign_blockers"])
		for preferred in ["resolve_combat", "skip_blocks", "end_phase"]:
			if _has_type(candidates, preferred):
				return _first_of_type(candidates, [preferred])
		return candidates[0]
	return candidates[0] if not candidates.is_empty() else {}


static func _hand_card_map(engine, seat: int) -> Dictionary:
	var out: Dictionary = {}
	var player: Dictionary = engine.state.get_player(seat)
	for raw in player.get("zones", {}).get("hand", []):
		var iid := int(raw)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		out[str(iid)] = str(card.get("card_id", ""))
	return out


static func _battlefield_card_map(engine, seat: int) -> Dictionary:
	var out: Dictionary = {}
	var player: Dictionary = engine.state.get_player(seat)
	for raw in player.get("zones", {}).get("battlefield", []):
		var iid := int(raw)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		out[str(iid)] = str(card.get("card_id", ""))
	return out


static func _decision_seat(engine) -> int:
	var st = engine.state
	var raw_decisions = st.pending_decisions
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var first = (raw_decisions as Array)[0]
		if first is Dictionary:
			return int((first as Dictionary).get("seat", st.active_seat))
	var pending: Dictionary = st.pending_decision
	if not pending.is_empty():
		var ptype := str(pending.get("type", ""))
		if ptype in ["operation_trigger", "ability_trigger", "trigger_order"]:
			return int(pending.get("seat", st.active_seat))
		if ptype == "combat":
			if str(pending.get("step", "")) == "blocks":
				var defenders: Array = pending.get("pending_defenders", [])
				if not defenders.is_empty():
					return int(defenders[0])
			return int(pending.get("attacker_seat", st.active_seat))
	return int(st.active_seat)


static func _filtered_actions(legal: Array, seat: int) -> Array:
	var filtered: Array = []
	for raw in legal:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if int(action.get("actor", -1)) != seat:
			continue
		if str(action.get("type", "")) == "concede":
			continue
		filtered.append(action)
	return filtered


static func _has_type(candidates: Array, action_type: String) -> bool:
	for raw in candidates:
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == action_type:
			return true
	return false


static func _first_of_type(candidates: Array, action_types: Array) -> Dictionary:
	for wanted in action_types:
		for raw in candidates:
			if raw is Dictionary and str((raw as Dictionary).get("type", "")) == str(wanted):
				return raw
	return {}
