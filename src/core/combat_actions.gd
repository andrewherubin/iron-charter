class_name CombatActions
extends RefCounted
## Minimal combat action helpers for M2 (unblocked + simple blocked combat slice).


static func validate_declare_attackers(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var state := engine.state
	if state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif state.phase == GameState.Phase.SETUP:
		result = engine._err(engine.ERROR_CODES.MATCH_NOT_STARTED)
	elif actor != state.active_seat:
		result = engine._err(engine.ERROR_CODES.NOT_ACTIVE_PLAYER)
	elif state.phase != GameState.Phase.COMBAT:
		result = engine._err(engine.ERROR_CODES.WRONG_PHASE)
	elif not state.pending_decision.is_empty() and str(state.pending_decision.get("type", "")) != "":
		result = engine._err(engine.ERROR_CODES.COMBAT_ALREADY_DECLARED)
	else:
		var payload: Dictionary = action.get("payload", {})
		var attackers: Array = payload.get("attackers", [])
		if attackers.is_empty():
			result = engine._err(engine.ERROR_CODES.INVALID_ACTION)
		else:
			var seen: Dictionary = {}
			for entry in attackers:
				if not (entry is Dictionary):
					result = engine._err(engine.ERROR_CODES.INVALID_ACTION)
					break
				var iid := int(entry.get("instance_id", -1))
				var target := int(entry.get("target_seat", -1))
				var card: Dictionary = state.card_instances.get(str(iid), {})
				if iid < 0 or seen.has(str(iid)):
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				seen[str(iid)] = true
				if card.is_empty() or int(card.get("controller_seat", -1)) != actor:
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if str(card.get("zone", "")) != "battlefield":
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if not bool(card.get("ready", false)) or bool(card.get("committed", false)):
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if bool(card.get("summoning_sick", false)):
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if not _is_valid_attack_target(state, actor, target):
					result = engine._err(engine.ERROR_CODES.INVALID_TARGET)
					break
	return result


static func _is_valid_attack_target(state: GameState, actor: int, target: int) -> bool:
	if target < 0 or target >= state.players.size() or target == actor:
		return false
	if not state.is_player_alive(target):
		return false
	var attacker_player := state.get_player(actor)
	var target_player := state.get_player(target)
	var attacker_team := str(attacker_player.get("team", ""))
	var target_team := str(target_player.get("team", ""))
	if attacker_team != "" and target_team != "" and attacker_team == target_team:
		return false
	return true


static func apply_declare_attackers(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var payload: Dictionary = action.get("payload", {})
	var declarations: Array = []
	for entry in payload.get("attackers", []):
		var iid := int(entry.get("instance_id", -1))
		var target := int(entry.get("target_seat", -1))
		var card: Dictionary = engine.state.card_instances[str(iid)]
		card["committed"] = true
		card["ready"] = false
		declarations.append({"instance_id": iid, "target_seat": target})
	engine.state.pending_decision = {
		"type": "combat",
		"step": "blocks",
		"attacker_seat": actor,
		"declarations": declarations,
		"blockers": [],
	}
	engine.state.step = GameState.Step.COMBAT_DECLARE_BLOCKERS
	engine._append_event(events, "attackers_declared", actor, {"declarations": GameState.canonicalize(declarations)})
	# Minimal trigger: resolve "attacked" operations for players who were targeted.
	var targets: Dictionary = {}
	for d in declarations:
		targets[str(int(d.get("target_seat", -1)))] = true
	for key in targets.keys():
		engine._resolve_triggered_operations(int(key), "attacked", events)


static func validate_assign_blockers(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var pending: Dictionary = engine.state.pending_decision
	var state := engine.state
	if state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif str(pending.get("type", "")) != "combat" or str(pending.get("step", "")) != "blocks":
		result = engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	else:
		var assignments: Array = action.get("payload", {}).get("assignments", [])
		var seen_blockers: Dictionary = {}
		for a in assignments:
			if not (a is Dictionary):
				result = engine._err(engine.ERROR_CODES.INVALID_ACTION)
				break
			var blocker_id := int(a.get("blocker_instance_id", -1))
			var attacker_id := int(a.get("attacker_instance_id", -1))
			var blocker: Dictionary = state.card_instances.get(str(blocker_id), {})
			if blocker_id < 0 or seen_blockers.has(str(blocker_id)) or blocker.is_empty():
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			seen_blockers[str(blocker_id)] = true
			if int(blocker.get("controller_seat", -1)) != actor:
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			if str(blocker.get("zone", "")) != "battlefield":
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			if not bool(blocker.get("ready", false)) or bool(blocker.get("committed", false)):
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
			var declaration := _find_declaration(pending, attacker_id)
			if declaration.is_empty():
				result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
				break
			if int(declaration.get("target_seat", -1)) != actor:
				result = engine._err(engine.ERROR_CODES.INVALID_BLOCKER)
				break
	return result


static func _find_declaration(pending: Dictionary, attacker_id: int) -> Dictionary:
	for entry in pending.get("declarations", []):
		if int(entry.get("instance_id", -1)) == attacker_id:
			return entry
	return {}


static func apply_assign_blockers(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var blockers: Array = pending.get("blockers", [])
	for a in action.get("payload", {}).get("assignments", []):
		var blocker_id := int(a.get("blocker_instance_id", -1))
		var attacker_id := int(a.get("attacker_instance_id", -1))
		var blocker: Dictionary = engine.state.card_instances[str(blocker_id)]
		blocker["committed"] = true
		blocker["ready"] = false
		blockers.append(
			{"blocker_instance_id": blocker_id, "attacker_instance_id": attacker_id, "defender_seat": actor}
		)
	pending["blockers"] = blockers
	pending["step"] = "resolve"
	engine.state.step = GameState.Step.COMBAT_DAMAGE
	engine._append_event(events, "blockers_assigned", actor, {"assignments": GameState.canonicalize(blockers)})


static func validate_skip_blocks(engine: GameEngine, actor: int) -> Dictionary:
	var result := {"ok": true}
	var pending: Dictionary = engine.state.pending_decision
	if engine.state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif str(pending.get("type", "")) != "combat" or str(pending.get("step", "")) != "blocks":
		result = engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	elif actor != int(pending.get("attacker_seat", -1)) and not _is_defender_for_pending(pending, actor):
		result = engine._err(engine.ERROR_CODES.NOT_ACTIVE_PLAYER)
	return result


static func _is_defender_for_pending(pending: Dictionary, actor: int) -> bool:
	for entry in pending.get("declarations", []):
		if int(entry.get("target_seat", -1)) == actor:
			return true
	return false


static func apply_skip_blocks(engine: GameEngine, actor: int, events: Array) -> void:
	engine.state.pending_decision["step"] = "resolve"
	engine.state.step = GameState.Step.COMBAT_DAMAGE
	engine._append_event(events, "blocks_skipped", actor, {})


static func validate_resolve_combat(engine: GameEngine, actor: int, _action: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var pending: Dictionary = engine.state.pending_decision
	if engine.state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif str(pending.get("type", "")) != "combat":
		result = engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	elif str(pending.get("step", "")) != "resolve":
		result = engine._err(engine.ERROR_CODES.BLOCKS_NOT_RESOLVED)
	elif actor != int(pending.get("attacker_seat", -1)):
		result = engine._err(engine.ERROR_CODES.NOT_ACTIVE_PLAYER)
	return result


static func apply_resolve_combat(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var declarations: Array = pending.get("declarations", [])
	var blockers: Array = pending.get("blockers", [])
	for entry in declarations:
		var iid := int(entry.get("instance_id", -1))
		var target := int(entry.get("target_seat", -1))
		var attacker: Dictionary = engine.state.card_instances.get(str(iid), {})
		if attacker.is_empty() or str(attacker.get("zone", "")) != "battlefield":
			continue
		var power := maxi(0, int(attacker.get("power", 0)))
		var assigned := _blockers_for_attacker(blockers, iid)
		if assigned.is_empty():
			_deal_unblocked(engine, actor, iid, target, power, events)
		else:
			_resolve_blocked(engine, actor, iid, attacker, assigned, action, events)
	_cleanup_destroyed(engine, events)
	engine.state.pending_decision = {}
	engine.state.step = GameState.Step.NONE
	engine._append_event(events, "combat_resolved", actor, {})


static func _blockers_for_attacker(blockers: Array, attacker_id: int) -> Array:
	var result: Array = []
	for b in blockers:
		if int(b.get("attacker_instance_id", -1)) == attacker_id:
			result.append(int(b.get("blocker_instance_id", -1)))
	return result


static func _deal_unblocked(engine: GameEngine, actor: int, iid: int, target: int, power: int, events: Array) -> void:
	if not _is_valid_attack_target(engine.state, actor, target):
		return
	var target_player := engine.state.get_player(target)
	var before := int(target_player.get("life", 0))
	var after: int = maxi(0, before - power)
	target_player["life"] = after
	(
		engine
		. _append_event(
			events,
			"combat_damage_to_player",
			actor,
			{
				"attacker_instance_id": iid,
				"target_seat": target,
				"damage": power,
				"life_before": before,
				"life_after": after
			},
		)
	)
	if after <= 0:
		engine._eliminate_player(target, "life_zero", events)


static func _resolve_blocked(
	engine: GameEngine,
	actor: int,
	attacker_id: int,
	attacker: Dictionary,
	blocker_ids: Array,
	action: Dictionary,
	events: Array
) -> void:
	var attacker_power := maxi(0, int(attacker.get("power", 0)))
	var order: Array = blocker_ids.duplicate()
	var provided: Dictionary = action.get("payload", {}).get("attacker_orders", {})
	if provided.has(str(attacker_id)):
		order = []
		for bid in provided[str(attacker_id)]:
			order.append(int(bid))
	# Each blocker deals damage to attacker simultaneously.
	for bid in blocker_ids:
		var blocker: Dictionary = engine.state.card_instances.get(str(int(bid)), {})
		if blocker.is_empty() or str(blocker.get("zone", "")) != "battlefield":
			continue
		var bpower := maxi(0, int(blocker.get("power", 0)))
		attacker["damage"] = int(attacker.get("damage", 0)) + bpower
		(
			engine
			. _append_event(
				events,
				"combat_damage_to_unit",
				actor,
				{"source_instance_id": int(bid), "target_instance_id": attacker_id, "damage": bpower},
			)
		)
	# Attacker assigns damage to blockers in order (lethal-first).
	# If multiple blockers and no valid order, use deterministic id order.
	if order.is_empty():
		order = blocker_ids.duplicate()
	var valid_order: Array = []
	for bid in order:
		if not blocker_ids.has(int(bid)):
			continue
		var b: Dictionary = engine.state.card_instances.get(str(int(bid)), {})
		if b.is_empty() or str(b.get("zone", "")) != "battlefield":
			continue
		valid_order.append(int(bid))
	var remaining := attacker_power
	for i in range(valid_order.size()):
		var bid := int(valid_order[i])
		var blocker: Dictionary = engine.state.card_instances.get(str(bid), {})
		var toughness := int(blocker.get("toughness", 0))
		var already := int(blocker.get("damage", 0))
		var lethal: int = maxi(0, toughness - already)
		var assign := 0
		if remaining <= 0:
			assign = 0
		elif remaining >= lethal:
			assign = lethal
		else:
			assign = remaining
		# if last valid blocker in order, dump remaining
		if i == valid_order.size() - 1:
			assign = remaining
		if assign > 0:
			blocker["damage"] = int(blocker.get("damage", 0)) + assign
			remaining -= assign
			(
				engine
				. _append_event(
					events,
					"combat_damage_to_unit",
					actor,
					{"source_instance_id": attacker_id, "target_instance_id": int(bid), "damage": assign},
				)
			)


static func _cleanup_destroyed(engine: GameEngine, events: Array) -> void:
	for player in engine.state.players:
		var battlefield: Array = player.get("zones", {}).get("battlefield", []).duplicate()
		for iid in battlefield:
			var card: Dictionary = engine.state.card_instances.get(str(int(iid)), {})
			if card.is_empty():
				continue
			var toughness := int(card.get("toughness", 0))
			var damage := int(card.get("damage", 0))
			if toughness > 0 and damage >= toughness:
				if str(card.get("kind", "")) == "leader":
					engine._destroy_or_sacrifice_leader(int(player.get("seat", -1)), int(iid), events, "destroyed")
				else:
					# Unit destroyed to discard.
					engine._remove_from_zone(player, "battlefield", int(iid))
					engine._add_to_zone(player, "discard_pile", int(iid))
					card["damage"] = 0
					card["committed"] = false
					card["ready"] = false
					engine._append_event(
						events, "unit_destroyed", int(player.get("seat", -1)), {"instance_id": int(iid)}
					)
