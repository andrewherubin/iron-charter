class_name CombatActions
extends RefCounted
## Minimal combat action helpers for M2 (unblocked combat slice).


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
				if iid < 0 or seen.has(str(iid)):
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				seen[str(iid)] = true
				var card: Dictionary = state.card_instances.get(str(iid), {})
				if card.is_empty():
					result = engine._err(engine.ERROR_CODES.INVALID_ATTACKER)
					break
				if int(card.get("controller_seat", -1)) != actor:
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
	var attackers: Array = payload.get("attackers", [])
	var declarations: Array = []
	for entry in attackers:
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


static func validate_skip_blocks(engine: GameEngine, actor: int) -> Dictionary:
	var result := {"ok": true}
	var pending: Dictionary = engine.state.pending_decision
	if engine.state.game_over:
		result = engine._err(engine.ERROR_CODES.GAME_OVER)
	elif str(pending.get("type", "")) != "combat" or str(pending.get("step", "")) != "blocks":
		result = engine._err(engine.ERROR_CODES.NOT_IN_COMBAT)
	elif actor != int(pending.get("attacker_seat", -1)):
		# Simplification: active player may proceed with no blocks. Full defender-block input comes later.
		result = engine._err(engine.ERROR_CODES.NOT_ACTIVE_PLAYER)
	return result


static func apply_skip_blocks(engine: GameEngine, actor: int, events: Array) -> void:
	engine.state.pending_decision["step"] = "resolve"
	engine.state.step = GameState.Step.COMBAT_DAMAGE
	engine._append_event(events, "blocks_skipped", actor, {})


static func validate_resolve_combat(engine: GameEngine, actor: int) -> Dictionary:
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


static func apply_resolve_combat(engine: GameEngine, actor: int, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var declarations: Array = pending.get("declarations", [])
	for entry in declarations:
		var iid := int(entry.get("instance_id", -1))
		var target := int(entry.get("target_seat", -1))
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty():
			continue
		var power := int(card.get("power", 0))
		if power < 0:
			power = 0
		if _is_valid_attack_target(engine.state, actor, target):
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
						"life_after": after,
					},
				)
			)
			if after <= 0:
				engine._eliminate_player(target, "life_zero", events)
	engine.state.pending_decision = {}
	engine.state.step = GameState.Step.NONE
	engine._append_event(events, "combat_resolved", actor, {})
