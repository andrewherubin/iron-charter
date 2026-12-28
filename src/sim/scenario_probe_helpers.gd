class_name ScenarioProbeHelpers
extends RefCounted
## Deterministic helpers shared by ScenarioProbe for content probing and
## action submission (extracted to keep ScenarioProbe under the lint file limit).

const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")

const PLAYER_SEAT := 0
const OPPONENT_SEAT := 1


static func _play_action_type(kind: String) -> String:
	match kind:
		"unit":
			return "deploy_unit"
		"infrastructure":
			return "deploy_infrastructure"
		"directive":
			return "play_directive"
		"operation":
			return "set_operation"
		_:
			return ""


static func _find_hand_card(engine, seat: int, card_id: String) -> int:
	for raw_id in engine.state.get_player(seat).get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(raw_id)), {})
		if str(card.get("card_id", "")) == card_id:
			return int(raw_id)
	return -1


static func _find_card_instance(engine, instance_id: int) -> Dictionary:
	return engine.state.card_instances.get(str(instance_id), {})


static func _find_legal_play(engine, action_type: String, instance_id: int, preferred_side: String = "") -> Dictionary:
	var required := {}
	if instance_id >= 0:
		required["instance_id"] = instance_id
	return _find_legal(engine, action_type, required, preferred_side)


static func _find_legal(engine, action_type: String, required: Dictionary, preferred_side: String = "") -> Dictionary:
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var best: Dictionary = {}
	var best_score := -999999
	for raw_action in legal:
		if not (raw_action is Dictionary):
			continue
		var action: Dictionary = raw_action
		if str(action.get("type", "")) != action_type:
			continue
		if int(action.get("actor", -1)) != PLAYER_SEAT:
			continue
		if not _payload_matches(action, required):
			continue
		if preferred_side == "":
			return action
		var score := _target_preference_score(engine, action, preferred_side)
		if best.is_empty() or score > best_score:
			best = action
			best_score = score
	return best


static func _preferred_side(def: Dictionary) -> String:
	var effects_list: Array = []
	var abilities_raw = def.get("abilities", [])
	if abilities_raw is Array:
		for raw_ab in abilities_raw:
			if raw_ab is Dictionary:
				var fx = (raw_ab as Dictionary).get("effects", [])
				if fx is Array:
					effects_list.append_array(fx)
	var activated = def.get("activated_ability", null)
	if activated is Dictionary:
		var act_fx = (activated as Dictionary).get("effects", [])
		if act_fx is Array:
			effects_list.append_array(act_fx)
	var persistent = def.get("persistent_effect", null)
	if persistent is Dictionary:
		var per_fx = (persistent as Dictionary).get("effects", [])
		if per_fx is Array:
			effects_list.append_array(per_fx)
	for raw_fx in effects_list:
		if not (raw_fx is Dictionary):
			continue
		var target = (raw_fx as Dictionary).get("target", null)
		if not (target is Dictionary):
			continue
		var scope := str((target as Dictionary).get("scope", ""))
		if (
			scope
			in [
				"opposing_unit",
				"opposing_infrastructure",
				"any_opponent",
				"any_permanent",
				"opposing_graveyard_card",
				"opponent_exile_card",
				"any_graveyard_card",
				"any_exile_card",
			]
		):
			return "opposing"
		if (
			scope
			in [
				"friendly_unit",
				"friendly_infrastructure",
				"friendly_leader",
				"friendly_permanent",
				"own_processed",
				"own_graveyard_card",
				"own_exile_card",
			]
		):
			return "friendly"
		if scope in ["opposing_processed"]:
			return "opposing"
		if scope in ["any_unit", "any_infrastructure", "any_processed"]:
			return "opposing"
	return ""


static func _target_preference_score(engine, action: Dictionary, preferred_side: String) -> int:
	var payload = action.get("payload", {})
	if not (payload is Dictionary):
		return 0
	var targets = (payload as Dictionary).get("targets", [])
	if not (targets is Array):
		return 0
	var score := 0
	for raw_target in targets:
		if not (raw_target is Dictionary):
			continue
		var target: Dictionary = raw_target
		var side := ""
		if target.has("seat"):
			side = "friendly" if int(target.get("seat", -1)) == PLAYER_SEAT else "opposing"
		elif target.has("instance_id"):
			var card: Dictionary = engine.state.card_instances.get(str(int(target.get("instance_id", -1))), {})
			var owner_seat := int(card.get("controller_seat", -1))
			side = "friendly" if owner_seat == PLAYER_SEAT else "opposing"
		if side == preferred_side:
			score += 1
		elif side != "":
			score -= 1
	return score


static func _payload_matches(action: Dictionary, required: Dictionary) -> bool:
	if required.is_empty():
		return true
	var payload = action.get("payload", {})
	if not (payload is Dictionary):
		return false
	for key in required.keys():
		if key == "timing":
			continue
		if int((payload as Dictionary).get(str(key), -999999)) != int(required[key]):
			return false
	return true


static func _submit(engine, action: Dictionary) -> Dictionary:
	var a: Dictionary = action.duplicate(true)
	a["action_id"] = engine.state.next_action_id
	return engine.submit_action(a)


static func _drain_pending(engine) -> void:
	for _i in range(24):
		var pending = engine.state.pending_decision
		var has_triggers: bool = not engine.state.pending_triggers.is_empty()
		if pending.is_empty() and not has_triggers:
			return
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		var chosen := _pick_pending_action(legal)
		if chosen.is_empty():
			return
		var result := _submit(engine, chosen)
		if not bool(result.get("ok", false)):
			return


static func _pick_pending_action(legal: Array) -> Dictionary:
	var preferred_order: Array[String] = [
		"resolve_trigger",
		"resolve_operation",
		"declare_attackers",
		"assign_blockers",
		"skip_blocks",
		"resolve_combat",
		"end_phase",
	]
	for action_type in preferred_order:
		for raw_action in legal:
			if (
				raw_action is Dictionary
				and str((raw_action as Dictionary).get("type", "")) == action_type
				and str((raw_action as Dictionary).get("type", "")) != "concede"
			):
				return raw_action
	for raw_action2 in legal:
		if raw_action2 is Dictionary and str((raw_action2 as Dictionary).get("type", "")) != "concede":
			return raw_action2
	return {}


static func _events_since(engine, baseline_size: int) -> Array:
	if baseline_size >= engine.event_log.size():
		return []
	return engine.event_log.slice(baseline_size)


static func _summarize_events(events: Array, engine) -> Dictionary:
	var fake := {"event_log": events, "state": engine.state}
	return BalanceMetricsScript.summarize(fake)


static func _ability_key(source_id: String, ability_index: int) -> String:
	return "%s#%d" % [source_id, ability_index]


static func _first_faction(def: Dictionary) -> String:
	var factions = def.get("factions", [])
	if factions is Array and not (factions as Array).is_empty():
		return str((factions as Array)[0])
	return str(def.get("faction", ""))


static func _prepare_ability_probe_state(engine, source_instance_id: int, ability: Dictionary) -> void:
	# Exert/commit costs require a ready, non-summoning-sick source unit. Cards
	# deployed during the same probe step are summoning sick, so ready the
	# source for the activated-ability probe (the real Exert eligibility rule is
	# exercised by curated tests and reset hooks).
	var cost = ability.get("cost", null)
	if cost is Array:
		for raw_component in cost as Array:
			if raw_component is Dictionary and str((raw_component as Dictionary).get("type", "")) == "commit":
				var source_card: Dictionary = engine.state.card_instances.get(str(source_instance_id), {})
				if not source_card.is_empty():
					source_card["ready"] = true
					source_card["committed"] = false
					source_card["summoning_sick"] = false
	_seed_condition_probe_counters(engine, ability)


static func _seed_condition_probe_counters(engine, ability: Dictionary) -> void:
	# Seed public counters/state referenced by closed conditions or event
	# filters so conditional alpha abilities resolve through their real path.
	var text := JSON.stringify(ability).to_lower()
	var p0: Dictionary = engine.state.get_player(PLAYER_SEAT)
	var p1: Dictionary = engine.state.get_player(OPPONENT_SEAT)
	if p0.is_empty() or p1.is_empty():
		return
	if text.contains("leverage") and DerivedState.get_player_counter(p0, "leverage") < 3:
		DerivedState.set_player_counter(p0, "leverage", 3)
	if text.contains("command") and DerivedState.get_player_counter(p0, "command") < 2:
		DerivedState.set_player_counter(p0, "command", 2)
	if text.contains('"counter":"debt"') or text.contains('"counter": "debt"'):
		var need := 1
		if text.contains('"n":2') or text.contains('"n": 2') or text.contains('"n":3') or text.contains('"n": 3'):
			need = 2
		if DerivedState.get_player_counter(p1, "debt") < need:
			DerivedState.set_player_counter(p1, "debt", need)


static func _drain_probe_pending(engine) -> void:
	for _i in range(24):
		if not engine.state.pending_decisions.is_empty():
			var chosen: Dictionary = {}
			for raw in LegalActionsScript.list_legal_actions(engine):
				if raw is Dictionary and str((raw as Dictionary).get("type", "")) == "answer_decision":
					chosen = raw
					break
			if chosen.is_empty():
				return
			var answer: Dictionary = chosen.duplicate(true)
			answer["action_id"] = engine.state.next_action_id
			if not bool(engine.submit_action(answer).get("ok", false)):
				return
			continue
		var pending: Dictionary = engine.state.pending_decision
		if not pending.is_empty():
			var pending_type := str(pending.get("type", ""))
			var chosen2: Dictionary = {}
			for raw2 in LegalActionsScript.list_legal_actions(engine):
				if not (raw2 is Dictionary):
					continue
				var action: Dictionary = raw2
				var action_type := str(action.get("type", ""))
				if action_type == "concede":
					continue
				if pending_type == "trigger_order" and action_type == "order_triggers":
					chosen2 = action
					break
				if pending_type == "ability_trigger" and action_type == "resolve_trigger":
					chosen2 = action
					break
				if pending_type == "operation_trigger" and action_type == "resolve_operation":
					chosen2 = action
					break
				if pending_type == "combat" and action_type in ["resolve_combat", "skip_blocks", "assign_blockers"]:
					chosen2 = action
					break
			if chosen2.is_empty():
				return
			var to_submit: Dictionary = chosen2.duplicate(true)
			to_submit["action_id"] = engine.state.next_action_id
			if not bool(engine.submit_action(to_submit).get("ok", false)):
				return
			continue
		if not engine.state.pending_triggers.is_empty():
			var events: Array = []
			engine._resolve_pending_triggers(events)
			if engine.state.pending_decisions.is_empty() and engine.state.pending_decision.is_empty():
				break
			continue
		break
