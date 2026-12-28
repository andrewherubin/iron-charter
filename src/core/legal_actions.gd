class_name LegalActions
extends RefCounted
## Deterministic legal action enumeration for UI, AI, simulation, and fuzz tests.

const MAX_COMBAT_COMBOS := 256
const MAX_BLOCK_COMBOS := 128
const PAYMENT_ACTION_TYPES: Array[String] = [
	"deploy_unit",
	"deploy_infrastructure",
	"play_directive",
	"set_operation",
	"deploy_leader",
	"activate_ability",
	"activate_doctrine",
]


static func pick_valid_action(engine: GameEngine, rng: RandomNumberGenerator) -> Dictionary:
	var candidates := list_legal_actions(engine)
	# Shuffle deterministically.
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	for action in candidates:
		var sim := _clone_engine(engine)
		var action_with_id: Dictionary = (action as Dictionary).duplicate(true)
		action_with_id["action_id"] = sim.state.next_action_id
		var result := sim.submit_action(action_with_id)
		if result.get("ok", false):
			return action
	return {}


static func list_valid_actions(engine: GameEngine) -> Array:
	var candidates := list_legal_actions(engine)
	var valid: Array = []
	for action in candidates:
		var sim := _clone_engine(engine)
		var action_with_id: Dictionary = (action as Dictionary).duplicate(true)
		action_with_id["action_id"] = sim.state.next_action_id
		var result := sim.submit_action(action_with_id)
		if result.get("ok", false):
			valid.append(action)
	return valid


static func _clone_engine(engine: GameEngine) -> GameEngine:
	var cloned_state = engine.state.clone()
	var sim = GameEngine.new(cloned_state)
	sim.event_log = engine.event_log.duplicate(true)
	sim.seen_action_ids = engine.seen_action_ids.duplicate(true)
	return sim


static func list_legal_actions(engine: GameEngine) -> Array:
	var actions: Array = []
	var state := engine.state
	if state.game_over:
		return actions
	if state.phase == GameState.Phase.SETUP:
		actions.append({"actor": state.active_seat, "type": GameEngine.ACTION_TYPES.START_MATCH, "payload": {}})
		return actions
	if not state.pending_decisions.is_empty():
		_append_canonical_pending_actions(state, actions)
		return actions
	var pending: Dictionary = state.pending_decision
	var pending_type := str(pending.get("type", ""))
	if pending_type == "operation_trigger":
		var seat := int(pending.get("seat", -1))
		var op_id := int(pending.get("instance_id", -1))
		var card: Dictionary = state.card_instances.get(str(op_id), {})
		var fx: Array = card.get("effects", [])
		var context: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
		context["source_instance_id"] = op_id
		for targets in EffectExecutor.target_options_for_effects(engine, seat, fx, card, context):
			(
				actions
				. append(
					{
						"actor": seat,
						"type": GameEngine.ACTION_TYPES.RESOLVE_OPERATION,
						"payload": {"targets": targets},
					}
				)
			)
	elif pending_type == "trigger_order":
		var seat3 := int(pending.get("seat", -1))
		for raw_trigger in pending.get("triggers", []):
			if raw_trigger is Dictionary:
				(
					actions
					. append(
						{
							"actor": seat3,
							"type": GameEngine.ACTION_TYPES.ORDER_TRIGGERS,
							"payload": {"trigger_index": int((raw_trigger as Dictionary).get("index", -1))},
						}
					)
				)
	elif pending_type == "ability_trigger":
		var seat2 := int(pending.get("seat", -1))
		var source_id := int(pending.get("source_instance_id", -1))
		var source_card: Dictionary = state.card_instances.get(str(source_id), {})
		if str(pending.get("source_kind", "ability")) == "doctrine":
			source_card = TriggerSystem.doctrine_source_for_seat(engine, seat2)
		var fx2: Array = pending.get("effects", [])
		var ctx2: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
		ctx2["source_instance_id"] = source_id
		for targets2 in EffectExecutor.target_options_for_effects(engine, seat2, fx2, source_card, ctx2):
			(
				actions
				. append(
					{
						"actor": seat2,
						"type": GameEngine.ACTION_TYPES.RESOLVE_TRIGGER,
						"payload": {"targets": targets2},
					}
				)
			)
	if pending_type in ["operation_trigger", "trigger_order", "ability_trigger"]:
		return actions
	var actor := state.active_seat
	# Concede is always legal for any living player.
	for p in state.players:
		if int(p.get("status", 0)) == GameState.PlayerStatus.ALIVE:
			actions.append({"actor": int(p.get("seat", -1)), "type": GameEngine.ACTION_TYPES.CONCEDE, "payload": {}})
	if state.pending_decision.is_empty():
		var forced_attackers_lock_combat := (
			state.phase == GameState.Phase.COMBAT
			and state.deferred_combat.is_empty()
			and CombatActions.has_forced_attackers(state, actor)
		)
		if not forced_attackers_lock_combat:
			actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.END_PHASE, "payload": {}})
		if state.phase == GameState.Phase.DEVELOPMENT:
			_append_process_actions(engine, actor, actions)
			_append_hand_play_actions(engine, actor, actions)
			_append_deploy_leader_actions(engine, actor, actions)
			_append_doctrine_actions(engine, actor, actions)
		_append_activated_ability_actions(engine, actor, actions)
	if state.phase == GameState.Phase.COMBAT:
		_append_combat_actions(engine, actor, actions)
	return actions


static func _append_canonical_pending_actions(state: GameState, actions: Array) -> void:
	var active_decision = state.pending_decisions[0]
	if active_decision is Dictionary:
		var decision: Dictionary = active_decision
		var decision_seat := int(decision.get("seat", -1))
		for response in DecisionManager.legal_responses_for_state(state, decision):
			(
				actions
				. append(
					{
						"actor": decision_seat,
						"type": GameEngine.ACTION_TYPES.ANSWER_DECISION,
						"payload":
						{
							"decision_id": int(decision.get("decision_id", 0)),
							"decision_kind": str(decision.get("kind", "")),
							"response": response,
						},
					}
				)
			)
	for p in state.players:
		if int(p.get("status", 0)) == GameState.PlayerStatus.ALIVE:
			actions.append({"actor": int(p.get("seat", -1)), "type": GameEngine.ACTION_TYPES.CONCEDE, "payload": {}})


static func _append_process_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	if not LimitsLedger.shared_available(engine, actor, LimitsLedger.SHARED_PROCESSING):
		return
	for instance_id in player.get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(instance_id)), {})
		if str(card.get("kind", "")) != "unit":
			continue
		var factions: Array = card.get("factions", [])
		if factions.size() == 1:
			(
				actions
				. append(
					{
						"actor": actor,
						"type": GameEngine.ACTION_TYPES.PROCESS_CARD,
						"payload": {"instance_id": int(instance_id), "resource_faction": str(factions[0])},
					}
				)
			)
		elif factions.size() == 2:
			for faction_id in factions:
				(
					actions
					. append(
						{
							"actor": actor,
							"type": GameEngine.ACTION_TYPES.PROCESS_CARD,
							"payload": {"instance_id": int(instance_id), "resource_faction": str(faction_id)},
						}
					)
				)


static func _append_hand_play_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	for instance_id in player.get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(instance_id)), {})
		var kind := str(card.get("kind", ""))
		var action_type := ""
		if kind == "unit":
			action_type = GameEngine.ACTION_TYPES.DEPLOY_UNIT
		elif kind == "infrastructure":
			action_type = GameEngine.ACTION_TYPES.DEPLOY_INFRASTRUCTURE
		elif kind == "directive":
			action_type = GameEngine.ACTION_TYPES.PLAY_DIRECTIVE
		elif kind == "operation":
			action_type = GameEngine.ACTION_TYPES.SET_OPERATION
		else:
			continue
		var raw_cost: Variant = CostManager.card_cost_raw(card)
		var cost_context := {"source_instance_id": int(instance_id), "reason": "play_card"}
		var payments := CostManager.enumerate_payments(engine, actor, raw_cost, cost_context)
		if payments.is_empty():
			continue
		if kind == "directive":
			_append_directive_actions(engine, actor, int(instance_id), card, payments, actions)
		else:
			for raw_payment in payments:
				(
					actions
					. append(
						{
							"actor": actor,
							"type": action_type,
							"payload": {"instance_id": int(instance_id), "payment": raw_payment},
						}
					)
				)


static func _append_directive_actions(
	engine: GameEngine, actor: int, instance_id: int, card: Dictionary, payments: Array, actions: Array
) -> void:
	var fx: Array = card.get("effects", [])
	var context := {"source_instance_id": instance_id}
	var options := EffectExecutor.target_options_for_effects(engine, actor, fx, card, context)
	for targets in options:
		var valid := EffectExecutor.validate_effect_targets(engine, actor, fx, targets, context)
		if not valid.get("ok", false):
			continue
		for raw_payment in payments:
			var payload := {"instance_id": instance_id, "payment": raw_payment}
			if not (targets as Array).is_empty():
				payload["targets"] = targets
			actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.PLAY_DIRECTIVE, "payload": payload})


static func _append_activated_ability_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	for raw_iid in player.get("zones", {}).get("battlefield", []):
		var iid := int(raw_iid)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty() or int(card.get("controller_seat", -1)) != actor:
			continue
		var abilities: Array = card.get("abilities", [])
		for idx in range(abilities.size()):
			var ab = abilities[idx]
			if not (ab is Dictionary) or str(ab.get("kind", "")) != "activated":
				continue
			var timing := str(ab.get("timing", "development"))
			if not _ability_timing_ok(engine, timing):
				continue
			if not LimitsLedger.is_available(engine, actor, card, idx, ab):
				continue
			var ability_selectors = ab.get("selectors", {})
			var cost_context := {
				"source_instance_id": iid,
				"reason": "activate_ability",
				"ability_selectors": ability_selectors if ability_selectors is Dictionary else {},
			}
			var payments := CostManager.enumerate_payments(
				engine, actor, CostManager.ability_cost_raw(ab), cost_context
			)
			if payments.is_empty():
				continue
			var fx: Array = ab.get("effects", [])
			var context := {"source_instance_id": iid}
			var options := EffectExecutor.target_options_for_effects(engine, actor, fx, card, context)
			for targets in options:
				var valid := EffectExecutor.validate_effect_targets(engine, actor, fx, targets, context)
				if not valid.get("ok", false):
					continue
				for raw_payment in payments:
					var payload := {"instance_id": iid, "ability_index": idx, "payment": raw_payment}
					if not (targets as Array).is_empty():
						payload["targets"] = targets
					actions.append(
						{"actor": actor, "type": GameEngine.ACTION_TYPES.ACTIVATE_ABILITY, "payload": payload}
					)


static func _ability_timing_ok(engine: GameEngine, timing: String) -> bool:
	var phase := engine.state.phase
	match timing:
		"development":
			return phase == GameState.Phase.DEVELOPMENT
		"combat":
			return phase == GameState.Phase.COMBAT
		"any":
			return phase == GameState.Phase.DEVELOPMENT or phase == GameState.Phase.COMBAT
	return false


static func _append_doctrine_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	var config: Dictionary = player.get("doctrine", {}).get("config", {})
	if config.is_empty() or not ContentRuntime.doctrine_config_has_activated_ability(config):
		return
	if not LimitsLedger.shared_available(engine, actor, LimitsLedger.SHARED_DOCTRINE_ACTIVATION):
		return
	var payments := CostManager.enumerate_payments(
		engine, actor, CostManager.ability_cost_raw(config), {"source_instance_id": -1, "reason": "activate_doctrine"}
	)
	if payments.is_empty():
		return
	var fx: Array = config.get("effects", [])
	var context := {"source_instance_id": -1}
	var options := EffectExecutor.target_options_for_effects(engine, actor, fx, config, context)
	for targets in options:
		var valid := EffectExecutor.validate_effect_targets(engine, actor, fx, targets, context)
		if not valid.get("ok", false):
			continue
		for raw_payment in payments:
			var payload := {"payment": raw_payment}
			if not (targets as Array).is_empty():
				payload["targets"] = targets
			actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.ACTIVATE_DOCTRINE, "payload": payload})


static func _append_deploy_leader_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	var leader: Dictionary = player.get("leader", {})
	var instance_id := int(leader.get("instance_id", -1))
	if instance_id < 0:
		return
	if not player.get("zones", {}).get("leader_zone", []).has(instance_id):
		return
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return
	var raw_cost: Variant = engine._leader_cost_raw(player, card)
	var payments := CostManager.enumerate_payments(
		engine, actor, raw_cost, {"source_instance_id": instance_id, "reason": "leader_deploy"}
	)
	for raw_payment in payments:
		actions.append(
			{"actor": actor, "type": GameEngine.ACTION_TYPES.DEPLOY_LEADER, "payload": {"payment": raw_payment}}
		)


static func _append_combat_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var state := engine.state
	var pending: Dictionary = state.pending_decision
	if pending.is_empty():
		var player := state.get_player(actor)
		var ready_attackers: Array = []
		for raw_iid in player.get("zones", {}).get("battlefield", []):
			var iid := int(raw_iid)
			var card: Dictionary = state.card_instances.get(str(iid), {})
			if _can_attack(card, actor):
				ready_attackers.append(iid)
		var targets := CombatActions.legal_attack_targets(state, actor)
		if ready_attackers.is_empty() or targets.is_empty():
			return
		var forced_ids := CombatActions.forced_attacker_ids(state, actor)
		_append_attack_declaration_options(actor, ready_attackers, targets, forced_ids, actions)
		return

	if str(pending.get("type", "")) != "combat":
		return
	if str(pending.get("step", "")) == "blocks":
		var pending_defenders: Array = pending.get("pending_defenders", [])
		if pending_defenders.is_empty():
			return
		var current_defender := int(pending_defenders[0])
		var defender_must_block := CombatActions.defender_requires_block(state, current_defender, pending)
		if not defender_must_block:
			actions.append({"actor": current_defender, "type": GameEngine.ACTION_TYPES.SKIP_BLOCKS, "payload": {}})
		if actor != current_defender:
			if not CombatActions.pending_has_block_requirement(state, pending):
				actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.SKIP_BLOCKS, "payload": {}})
		_append_blocker_assignment_options(engine, current_defender, pending, actions)
	elif str(pending.get("step", "")) == "resolve":
		(
			actions
			. append(
				{
					"actor": int(pending.get("attacker_seat", actor)),
					"type": GameEngine.ACTION_TYPES.RESOLVE_COMBAT,
					"payload": {},
				}
			)
		)


static func _append_attack_declaration_options(
	actor: int, ready_attackers: Array, targets: Array, forced_ids: Array, actions: Array
) -> void:
	var seen: Dictionary = {}
	var forced: Array = []
	for raw_forced in forced_ids:
		var forced_id := int(raw_forced)
		if ready_attackers.has(forced_id):
			forced.append(forced_id)
	forced.sort()
	var optional_attackers: Array = []
	for raw_iid in ready_attackers:
		var iid := int(raw_iid)
		if not forced.has(iid):
			optional_attackers.append(iid)
	# Single-attacker declarations stay available when no forced attacker restricts them.
	if forced.is_empty():
		for iid2 in ready_attackers:
			for target in targets:
				var payload := {"attackers": [{"instance_id": int(iid2), "target_seat": int(target)}]}
				var key := JSON.stringify(payload)
				if seen.has(key):
					continue
				seen[key] = true
				actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.DECLARE_ATTACKERS, "payload": payload})
	var total := 1
	for _i in range(forced.size()):
		total *= targets.size()
		if total > MAX_COMBAT_COMBOS:
			break
	if total <= MAX_COMBAT_COMBOS:
		for _i in range(optional_attackers.size()):
			total *= targets.size() + 1
			if total > MAX_COMBAT_COMBOS:
				break
	if total <= MAX_COMBAT_COMBOS:
		var combos: Array = []
		_build_attack_combos(forced, optional_attackers, targets, 0, 0, [], combos, MAX_COMBAT_COMBOS)
		for combo in combos:
			if (combo as Array).is_empty():
				continue
			var payload2 := {"attackers": combo}
			var key2 := JSON.stringify(payload2)
			if seen.has(key2):
				continue
			seen[key2] = true
			actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.DECLARE_ATTACKERS, "payload": payload2})
	else:
		# Large boards: mass-attack presets include every ready attacker, so forced attackers are never hidden.
		for target in targets:
			var all_attackers: Array = []
			for iid3 in ready_attackers:
				all_attackers.append({"instance_id": int(iid3), "target_seat": int(target)})
			var key3 := JSON.stringify({"attackers": all_attackers})
			if seen.has(key3):
				continue
			seen[key3] = true
			actions.append(
				{
					"actor": actor,
					"type": GameEngine.ACTION_TYPES.DECLARE_ATTACKERS,
					"payload": {"attackers": all_attackers}
				}
			)


static func _build_attack_combos(
	forced_attackers: Array,
	optional_attackers: Array,
	targets: Array,
	forced_index: int,
	optional_index: int,
	current: Array,
	combos: Array,
	limit: int
) -> void:
	if combos.size() >= limit:
		return
	if forced_index < forced_attackers.size():
		var forced_iid := int(forced_attackers[forced_index])
		for target in targets:
			current.append({"instance_id": forced_iid, "target_seat": int(target)})
			_build_attack_combos(
				forced_attackers, optional_attackers, targets, forced_index + 1, optional_index, current, combos, limit
			)
			current.pop_back()
			if combos.size() >= limit:
				return
		return
	if optional_index < optional_attackers.size():
		# Option: idle (only non-forced attackers may stay back).
		_build_attack_combos(
			forced_attackers, optional_attackers, targets, forced_index, optional_index + 1, current, combos, limit
		)
		var optional_iid := int(optional_attackers[optional_index])
		for target in targets:
			current.append({"instance_id": optional_iid, "target_seat": int(target)})
			_build_attack_combos(
				forced_attackers, optional_attackers, targets, forced_index, optional_index + 1, current, combos, limit
			)
			current.pop_back()
			if combos.size() >= limit:
				return
		return
	if not current.is_empty():
		combos.append(current.duplicate(true))


static func _append_blocker_assignment_options(
	engine: GameEngine, defender: int, pending: Dictionary, actions: Array
) -> void:
	var state := engine.state
	var player := state.get_player(defender)
	var legal_blockers: Array = []
	for raw_iid in player.get("zones", {}).get("battlefield", []):
		var blocker_id := int(raw_iid)
		var blocker: Dictionary = state.card_instances.get(str(blocker_id), {})
		if _can_block(blocker, defender):
			legal_blockers.append(blocker_id)
	var attacker_ids: Array = []
	for decl in pending.get("declarations", []):
		if int(decl.get("target_seat", -1)) != defender:
			continue
		var attacker_id := int(decl.get("instance_id", -1))
		var attacker_card: Dictionary = state.card_instances.get(str(attacker_id), {})
		if CapabilityRules.cannot_be_blocked(attacker_card):
			continue
		attacker_ids.append(attacker_id)
	if legal_blockers.is_empty() or attacker_ids.is_empty():
		return
	# Single assignments are always included for the UI builder and simple bots.
	var seen: Dictionary = {}
	for bid in legal_blockers:
		for aid in attacker_ids:
			var single_assignments := [{"blocker_instance_id": bid, "attacker_instance_id": aid}]
			if not CombatActions.assignments_satisfy_must_be_blocked(state, defender, pending, single_assignments):
				continue
			var payload := {"assignments": single_assignments}
			var key := JSON.stringify(payload)
			if seen.has(key):
				continue
			seen[key] = true
			actions.append({"actor": defender, "type": GameEngine.ACTION_TYPES.ASSIGN_BLOCKERS, "payload": payload})
	# Combined assignments (multiple blockers blocking one or several attackers).
	var total := 1
	for _i in range(legal_blockers.size()):
		total *= attacker_ids.size() + 1
		if total > MAX_BLOCK_COMBOS:
			break
	if total <= MAX_BLOCK_COMBOS:
		var combos: Array = []
		_build_block_combos(legal_blockers, attacker_ids, 0, [], combos, MAX_BLOCK_COMBOS)
		for combo in combos:
			if (combo as Array).is_empty():
				continue
			if not CombatActions.assignments_satisfy_must_be_blocked(state, defender, pending, combo):
				continue
			var payload2 := {"assignments": combo}
			var key2 := JSON.stringify(payload2)
			if seen.has(key2):
				continue
			seen[key2] = true
			actions.append({"actor": defender, "type": GameEngine.ACTION_TYPES.ASSIGN_BLOCKERS, "payload": payload2})
	else:
		for aid in attacker_ids:
			var all_blocks: Array = []
			for bid in legal_blockers:
				all_blocks.append({"blocker_instance_id": bid, "attacker_instance_id": int(aid)})
			if not CombatActions.assignments_satisfy_must_be_blocked(state, defender, pending, all_blocks):
				continue
			var key3 := JSON.stringify({"assignments": all_blocks})
			if seen.has(key3):
				continue
			seen[key3] = true
			actions.append(
				{
					"actor": defender,
					"type": GameEngine.ACTION_TYPES.ASSIGN_BLOCKERS,
					"payload": {"assignments": all_blocks}
				}
			)
	# Guarantee at least one legal block assignment when must_be_blocked requires it,
	# even when combination caps would otherwise hide valid covering assignments.
	if not CombatActions.defender_requires_block(state, defender, pending):
		return
	var required := CombatActions.must_be_blocked_attacker_ids(state, defender, pending)
	if required.is_empty():
		return
	var greedy: Array = []
	for index in range(mini(required.size(), legal_blockers.size())):
		greedy.append({"blocker_instance_id": int(legal_blockers[index]), "attacker_instance_id": int(required[index])})
	var greedy_payload := {"assignments": greedy}
	var greedy_key := JSON.stringify(greedy_payload)
	if not seen.has(greedy_key):
		seen[greedy_key] = true
		actions.append({"actor": defender, "type": GameEngine.ACTION_TYPES.ASSIGN_BLOCKERS, "payload": greedy_payload})


static func _build_block_combos(
	blockers: Array, attackers: Array, index: int, current: Array, combos: Array, limit: int
) -> void:
	if combos.size() >= limit:
		return
	if index >= blockers.size():
		combos.append(current.duplicate(true))
		return
	# Option: do not block with this blocker.
	_build_block_combos(blockers, attackers, index + 1, current, combos, limit)
	var bid := int(blockers[index])
	for aid in attackers:
		current.append({"blocker_instance_id": bid, "attacker_instance_id": int(aid)})
		_build_block_combos(blockers, attackers, index + 1, current, combos, limit)
		current.pop_back()
		if combos.size() >= limit:
			return


static func _is_combat_capable(card: Dictionary, actor: int) -> bool:
	return DerivedState._is_combat_capable(card, actor)


static func _can_attack(card: Dictionary, actor: int) -> bool:
	return DerivedState.can_attack(card, actor)


static func _can_block(card: Dictionary, actor: int) -> bool:
	return DerivedState.can_block(card, actor)


static func _legal_targets(state: GameState, actor: int) -> Array:
	var selector := {"controller": "opposing", "zone": "player", "kinds": ["player"]}
	return SelectorResolver.legal_players(state, actor, selector)


static func _is_defender_for_pending(pending: Dictionary, actor: int) -> bool:
	for entry in pending.get("declarations", []):
		if int(entry.get("target_seat", -1)) == actor:
			return true
	return false


static func _cost_is_zero(cost: Dictionary) -> bool:
	if int(cost.get("generic", 0)) != 0:
		return false
	var pips: Dictionary = cost.get("pips", {})
	for k in pips.keys():
		if int(pips[k]) != 0:
			return false
	return true


static func _available_resources(resources: Dictionary, resource_id: String) -> int:
	var raw = resources.get(resource_id, {})
	if not (raw is Dictionary):
		return 0
	return int((raw as Dictionary).get("available", 0))


static func _find_simple_payment(player: Dictionary, cost: Dictionary) -> Dictionary:
	return CostManager.resource_payment_for_player(player, cost)


static func _invalid_cost_info() -> Dictionary:
	return {"ok": false, "cost": {}, "context": {}}


static func _hand_cost_info(engine: GameEngine, payload: Dictionary) -> Dictionary:
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return _invalid_cost_info()
	return {
		"ok": true,
		"cost": CostManager.card_cost_raw(card),
		"context": {"source_instance_id": instance_id, "reason": "play_card"},
	}


static func _leader_cost_info(engine: GameEngine, player: Dictionary) -> Dictionary:
	var raw_leader = player.get("leader", {})
	var leader: Dictionary = raw_leader if raw_leader is Dictionary else {}
	var leader_id := int(leader.get("instance_id", -1))
	if leader_id < 0 or not player.get("zones", {}).get("leader_zone", []).has(leader_id):
		return _invalid_cost_info()
	var leader_card: Dictionary = engine.state.card_instances.get(str(leader_id), {})
	if leader_card.is_empty():
		return _invalid_cost_info()
	return {
		"ok": true,
		"cost": engine._leader_cost_raw(player, leader_card),
		"context": {"source_instance_id": leader_id, "reason": "leader_deploy"},
	}


static func _ability_cost_info(engine: GameEngine, payload: Dictionary) -> Dictionary:
	var ability_iid := int(payload.get("instance_id", -1))
	var ability_index := int(payload.get("ability_index", -1))
	var card: Dictionary = engine.state.card_instances.get(str(ability_iid), {})
	var abilities = card.get("abilities", [])
	if not (abilities is Array) or ability_index < 0 or ability_index >= (abilities as Array).size():
		return _invalid_cost_info()
	var raw_ability = (abilities as Array)[ability_index]
	if not (raw_ability is Dictionary) or str((raw_ability as Dictionary).get("kind", "")) != "activated":
		return _invalid_cost_info()
	var ability: Dictionary = raw_ability
	var ability_selectors = ability.get("selectors", {})
	return {
		"ok": true,
		"cost": CostManager.ability_cost_raw(ability),
		"context":
		{
			"source_instance_id": ability_iid,
			"reason": "activate_ability",
			"ability_selectors": ability_selectors if ability_selectors is Dictionary else {},
		},
	}


static func _doctrine_cost_info(player: Dictionary) -> Dictionary:
	var raw_doctrine = player.get("doctrine", {})
	var doctrine: Dictionary = raw_doctrine if raw_doctrine is Dictionary else {}
	var raw_config = doctrine.get("config", {})
	if not (raw_config is Dictionary) or (raw_config as Dictionary).is_empty():
		return _invalid_cost_info()
	if not ContentRuntime.doctrine_config_has_activated_ability(raw_config):
		return _invalid_cost_info()
	return {
		"ok": true,
		"cost": CostManager.ability_cost_raw(raw_config),
		"context": {"source_instance_id": -1, "reason": "activate_doctrine"},
	}


static func _action_cost_info(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := _invalid_cost_info()
	var action_type := str(action.get("type", ""))
	var player: Dictionary = engine.state.get_player(actor)
	if action_type in PAYMENT_ACTION_TYPES and not player.is_empty():
		var raw_payload = action.get("payload", {})
		var payload: Dictionary = raw_payload if raw_payload is Dictionary else {}
		if action_type in ["deploy_unit", "deploy_infrastructure", "play_directive", "set_operation"]:
			result = _hand_cost_info(engine, payload)
		elif action_type == "deploy_leader":
			result = _leader_cost_info(engine, player)
		elif action_type == "activate_ability":
			result = _ability_cost_info(engine, payload)
		elif action_type == "activate_doctrine":
			result = _doctrine_cost_info(player)
	return result


## Returns the normalized resource cost for a payment-bearing action, or {} if
## the action is not payment-bearing or references invalid state. Rules live
## here so UI/AI can present payment choices without reimplementing cost logic.
static func payment_cost_for_action(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var info := _action_cost_info(engine, actor, action)
	if not bool(info.get("ok", false)):
		return {}
	var raw_cost = info.get("cost", {})
	if (
		raw_cost is Dictionary
		and not (raw_cost as Dictionary).has("type")
		and not (raw_cost as Dictionary).has("component")
	):
		var copy: Dictionary = (raw_cost as Dictionary).duplicate(true)
		var raw_pips = copy.get("pips", {})
		var pips: Dictionary = raw_pips.duplicate(true) if raw_pips is Dictionary else {}
		return {"generic": int(copy.get("generic", 0)), "pips": pips}
	return CostManager.resource_cost(raw_cost)


## Describes payment requirements/availability for a payment-bearing action.
## UI uses this to build an interactive payment chooser; returns {} for actions
## that are not payment-bearing or reference invalid state.
static func payment_plan(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var action_type := str(action.get("type", ""))
	if action_type not in PAYMENT_ACTION_TYPES:
		return {}
	var cost := payment_cost_for_action(engine, actor, action)
	if cost.is_empty():
		return {}
	var player: Dictionary = engine.state.get_player(actor)
	if player.is_empty():
		return {}
	var resources_raw = player.get("resources", {})
	var resources: Dictionary = resources_raw if resources_raw is Dictionary else {}
	var required: Dictionary = {}
	var raw_pips = cost.get("pips", {})
	if raw_pips is Dictionary:
		for faction_id in (raw_pips as Dictionary).keys():
			var amount := int((raw_pips as Dictionary)[faction_id])
			if amount > 0:
				required[str(faction_id)] = amount
	var available: Dictionary = {}
	var spare: Dictionary = {}
	var spare_colors := 0
	for resource_id in GameState.RESOURCE_IDS:
		var raw_res = resources.get(resource_id, {})
		var avail := int((raw_res as Dictionary).get("available", 0)) if raw_res is Dictionary else 0
		available[resource_id] = avail
		var spare_amount: int = maxi(0, avail - int(required.get(resource_id, 0)))
		spare[resource_id] = spare_amount
		if spare_amount > 0:
			spare_colors += 1
	var generic := maxi(0, int(cost.get("generic", 0)))
	var default_payment := _find_simple_payment(player, cost)
	return {
		"cost": {"generic": generic, "pips": required.duplicate(true)},
		"required": required,
		"available": available,
		"spare": spare,
		"generic": generic,
		"default": default_payment,
		"needs_choice": generic > 0 and not default_payment.is_empty() and spare_colors > 1,
		"factions": GameState.RESOURCE_IDS.duplicate(),
		"resources": GameState.RESOURCE_IDS.duplicate(),
	}


## Engine validation for a candidate payment on a payment-bearing action.
static func payment_is_valid(engine: GameEngine, actor: int, action: Dictionary, payment: Variant) -> bool:
	var info := _action_cost_info(engine, actor, action)
	if not bool(info.get("ok", false)):
		return false
	return bool(
		CostManager.validate(engine, actor, info.get("cost", {}), payment, info.get("context", {})).get("ok", false)
	)
