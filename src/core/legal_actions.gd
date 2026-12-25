class_name LegalActions
extends RefCounted
## Minimal legal action enumeration for M2 testing/bot/fuzz.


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

	var pending: Dictionary = state.pending_decision
	if str(pending.get("type", "")) == "operation_trigger":
		var seat := int(pending.get("seat", -1))
		var op_id := int(pending.get("instance_id", -1))
		var card: Dictionary = engine.state.card_instances.get(str(op_id), {})
		var fx: Array = card.get("effects", [])
		var may := bool(pending.get("may", card.get("may", true)))
		if fx.size() == 1:
			var effect: Dictionary = fx[0]
			var op := str(effect.get("op", ""))
			var scope := str(effect.get("target", {}).get("scope", ""))
			if op == "deal_damage_to_player":
				for tseat in _legal_player_targets(engine.state, seat, scope):
					(
						actions
						. append(
							{
								"actor": seat,
								"type": GameEngine.ACTION_TYPES.RESOLVE_OPERATION,
								"payload": {"targets": [{"seat": tseat}]},
							}
						)
					)
			elif op in ["deal_damage", "destroy_permanent", "return_to_hand"]:
				for tid in _legal_unit_targets(engine.state, seat, scope):
					(
						actions
						. append(
							{
								"actor": seat,
								"type": GameEngine.ACTION_TYPES.RESOLVE_OPERATION,
								"payload": {"targets": [{"instance_id": tid}]},
							}
						)
					)
			else:
				actions.append(
					{"actor": seat, "type": GameEngine.ACTION_TYPES.RESOLVE_OPERATION, "payload": {"targets": []}}
				)
		else:
			actions.append(
				{"actor": seat, "type": GameEngine.ACTION_TYPES.RESOLVE_OPERATION, "payload": {"targets": []}}
			)
		if may:
			actions.append({"actor": seat, "type": GameEngine.ACTION_TYPES.DECLINE_OPERATION, "payload": {}})
		return actions

	var actor := state.active_seat
	# End phase is always legal for active player when no pending combat decision.
	if state.pending_decision.is_empty():
		actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.END_PHASE, "payload": {}})
	# Concede is always legal for any living player.
	for p in state.players:
		if int(p.get("status", 0)) == GameState.PlayerStatus.ALIVE:
			actions.append({"actor": int(p.get("seat", -1)), "type": GameEngine.ACTION_TYPES.CONCEDE, "payload": {}})

	if state.phase == GameState.Phase.DEVELOPMENT and state.pending_decision.is_empty():
		_append_process_actions(engine, actor, actions)
		_append_hand_play_actions(engine, actor, actions)
		_append_deploy_leader_actions(engine, actor, actions)
		_append_doctrine_actions(engine, actor, actions)

	if state.phase == GameState.Phase.COMBAT:
		_append_combat_actions(engine, actor, actions)

	return actions


static func _append_process_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	if bool(player.get("turn", {}).get("has_processed", false)):
		return
	for instance_id in player.get("zones", {}).get("hand", []):
		var card: Dictionary = engine.state.card_instances.get(str(int(instance_id)), {})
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
		var payment := _find_simple_payment(player, card.get("cost", {}))
		if payment.is_empty() and not _cost_is_zero(card.get("cost", {})):
			continue
		if kind == "directive":
			_append_directive_actions(engine, actor, int(instance_id), card, payment, actions)
		else:
			actions.append(
				{"actor": actor, "type": action_type, "payload": {"instance_id": int(instance_id), "payment": payment}}
			)


static func _append_directive_actions(
	engine: GameEngine, actor: int, instance_id: int, card: Dictionary, payment: Dictionary, actions: Array
) -> void:
	var fx: Array = card.get("effects", [])
	if fx.is_empty():
		actions.append(
			{
				"actor": actor,
				"type": GameEngine.ACTION_TYPES.PLAY_DIRECTIVE,
				"payload": {"instance_id": instance_id, "payment": payment}
			}
		)
		return
	if fx.size() != 1:
		actions.append(
			{
				"actor": actor,
				"type": GameEngine.ACTION_TYPES.PLAY_DIRECTIVE,
				"payload": {"instance_id": instance_id, "payment": payment}
			}
		)
		return
	var effect: Dictionary = fx[0]
	var op := str(effect.get("op", ""))
	var scope := str(effect.get("target", {}).get("scope", ""))
	if op == "deal_damage_to_player":
		for seat in _legal_player_targets(engine.state, actor, scope):
			actions.append(
				{
					"actor": actor,
					"type": GameEngine.ACTION_TYPES.PLAY_DIRECTIVE,
					"payload": {"instance_id": instance_id, "payment": payment, "targets": [{"seat": seat}]}
				}
			)
		return
	if op in ["deal_damage", "destroy_permanent", "return_to_hand"]:
		for tid in _legal_unit_targets(engine.state, actor, scope):
			actions.append(
				{
					"actor": actor,
					"type": GameEngine.ACTION_TYPES.PLAY_DIRECTIVE,
					"payload": {"instance_id": instance_id, "payment": payment, "targets": [{"instance_id": tid}]}
				}
			)
		return
	actions.append(
		{
			"actor": actor,
			"type": GameEngine.ACTION_TYPES.PLAY_DIRECTIVE,
			"payload": {"instance_id": instance_id, "payment": payment}
		}
	)


static func _legal_player_targets(state: GameState, actor: int, scope: String) -> Array:
	var out: Array = []
	for p in state.players:
		var seat := int(p.get("seat", -1))
		if not state.is_player_alive(seat):
			continue
		var actor_team := str(state.get_player(actor).get("team", ""))
		var target_team := str(p.get("team", ""))
		var is_opponent := seat != actor and (actor_team == "" or target_team == "" or actor_team != target_team)
		var ok := false
		match scope:
			"any_player":
				ok = true
			"any_opponent", "specific_opponent":
				ok = is_opponent
			"active_player":
				ok = seat == state.active_seat
		if ok:
			out.append(seat)
	return out


static func _legal_unit_targets(state: GameState, actor: int, scope: String) -> Array:
	var out: Array = []
	for p in state.players:
		for iid in p.get("zones", {}).get("battlefield", []):
			var card: Dictionary = state.card_instances.get(str(int(iid)), {})
			if card.is_empty():
				continue
			var controller := int(card.get("controller_seat", -1))
			var actor_team := str(state.get_player(actor).get("team", ""))
			var target_team := str(state.get_player(controller).get("team", ""))
			var is_opponent := (
				controller != actor and (actor_team == "" or target_team == "" or actor_team != target_team)
			)
			var ok := false
			match scope:
				"any_unit", "any_permanent":
					ok = true
				"friendly_unit":
					ok = controller == actor
				"opposing_unit":
					ok = is_opponent
			if ok:
				out.append(int(iid))
	return out


static func _append_doctrine_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var player := engine.state.get_player(actor)
	if bool(player.get("turn", {}).get("doctrine_activated", false)):
		return
	var config: Dictionary = player.get("doctrine", {}).get("config", {})
	if config.is_empty():
		return
	var cost: Dictionary = config.get("cost", {})
	var payment := _find_simple_payment(player, cost)
	if payment.is_empty() and not _cost_is_zero(cost):
		return
	var fx: Array = config.get("effects", [])
	if fx.is_empty():
		actions.append(
			{"actor": actor, "type": GameEngine.ACTION_TYPES.ACTIVATE_DOCTRINE, "payload": {"payment": payment}}
		)
		return
	if fx.size() == 1:
		var effect: Dictionary = fx[0]
		var op := str(effect.get("op", ""))
		var scope := str(effect.get("target", {}).get("scope", ""))
		if op == "deal_damage_to_player":
			for seat in _legal_player_targets(engine.state, actor, scope):
				actions.append(
					{
						"actor": actor,
						"type": GameEngine.ACTION_TYPES.ACTIVATE_DOCTRINE,
						"payload": {"payment": payment, "targets": [{"seat": seat}]}
					}
				)
			return
		if op in ["deal_damage", "destroy_permanent", "return_to_hand"]:
			for tid in _legal_unit_targets(engine.state, actor, scope):
				actions.append(
					{
						"actor": actor,
						"type": GameEngine.ACTION_TYPES.ACTIVATE_DOCTRINE,
						"payload": {"payment": payment, "targets": [{"instance_id": tid}]}
					}
				)
			return
	actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.ACTIVATE_DOCTRINE, "payload": {"payment": payment}})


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
	var cost: Dictionary = card.get("cost", {}).duplicate(true)
	cost["generic"] = int(cost.get("generic", 0)) + int(leader.get("tax_generic", 0))
	var payment := _find_simple_payment(player, cost)
	if payment.is_empty() and not _cost_is_zero(cost):
		return
	(
		actions
		. append(
			{
				"actor": actor,
				"type": GameEngine.ACTION_TYPES.DEPLOY_LEADER,
				"payload": {"payment": payment},
			}
		)
	)


static func _append_combat_actions(engine: GameEngine, actor: int, actions: Array) -> void:
	var state := engine.state
	var pending: Dictionary = state.pending_decision
	if pending.is_empty():
		# Declare single-attacker actions (minimal but legal). No-attack = end_phase.
		var player := state.get_player(actor)
		for instance_id in player.get("zones", {}).get("battlefield", []):
			var card: Dictionary = state.card_instances.get(str(int(instance_id)), {})
			if not _can_attack(card, actor):
				continue
			for target in _legal_targets(state, actor):
				(
					actions
					. append(
						{
							"actor": actor,
							"type": GameEngine.ACTION_TYPES.DECLARE_ATTACKERS,
							"payload": {"attackers": [{"instance_id": int(instance_id), "target_seat": target}]},
						}
					)
				)
		return

	if str(pending.get("type", "")) != "combat":
		return
	if str(pending.get("step", "")) == "blocks":
		# defender skip
		for p in state.players:
			var seat := int(p.get("seat", -1))
			if seat == actor:
				continue
			if _is_defender_for_pending(pending, seat):
				actions.append({"actor": seat, "type": GameEngine.ACTION_TYPES.SKIP_BLOCKS, "payload": {}})
		# active player skip
		actions.append({"actor": actor, "type": GameEngine.ACTION_TYPES.SKIP_BLOCKS, "payload": {}})
		# simple single-block assignments
		for p in state.players:
			var seat := int(p.get("seat", -1))
			if seat == actor or not _is_defender_for_pending(pending, seat):
				continue
			for blocker_id in p.get("zones", {}).get("battlefield", []):
				var blocker: Dictionary = state.card_instances.get(str(int(blocker_id)), {})
				if not _can_block(blocker, seat):
					continue
				for decl in pending.get("declarations", []):
					if int(decl.get("target_seat", -1)) != seat:
						continue
					(
						actions
						. append(
							{
								"actor": seat,
								"type": GameEngine.ACTION_TYPES.ASSIGN_BLOCKERS,
								"payload":
								{
									"assignments":
									[
										{
											"blocker_instance_id": int(blocker_id),
											"attacker_instance_id": int(decl.get("instance_id", -1)),
										}
									]
								},
							}
						)
					)
	elif str(pending.get("step", "")) == "resolve":
		actions.append(
			{
				"actor": int(pending.get("attacker_seat", actor)),
				"type": GameEngine.ACTION_TYPES.RESOLVE_COMBAT,
				"payload": {}
			}
		)


static func _can_attack(card: Dictionary, actor: int) -> bool:
	if card.is_empty():
		return false
	if int(card.get("controller_seat", -1)) != actor:
		return false
	if str(card.get("zone", "")) != "battlefield":
		return false
	if not bool(card.get("ready", false)) or bool(card.get("committed", false)):
		return false
	if bool(card.get("summoning_sick", false)):
		return false
	return true


static func _can_block(card: Dictionary, actor: int) -> bool:
	if card.is_empty():
		return false
	if int(card.get("controller_seat", -1)) != actor:
		return false
	if str(card.get("zone", "")) != "battlefield":
		return false
	if not bool(card.get("ready", false)) or bool(card.get("committed", false)):
		return false
	return true


static func _legal_targets(state: GameState, actor: int) -> Array:
	var targets: Array = []
	var attacker_player := state.get_player(actor)
	for p in state.players:
		var seat := int(p.get("seat", -1))
		if seat == actor or not state.is_player_alive(seat):
			continue
		var attacker_team := str(attacker_player.get("team", ""))
		var target_team := str(p.get("team", ""))
		if attacker_team != "" and target_team != "" and attacker_team == target_team:
			continue
		targets.append(seat)
	return targets


static func _is_defender_for_pending(pending: Dictionary, actor: int) -> bool:
	for entry in pending.get("declarations", []):
		if int(entry.get("target_seat", -1)) == actor:
			return true
	return false


static func _cost_is_zero(cost: Dictionary) -> bool:
	if int(cost.get("generic", 0)) != 0:
		return false
	for k in cost.get("pips", {}).keys():
		if int(cost["pips"][k]) != 0:
			return false
	return true


static func _find_simple_payment(player: Dictionary, cost: Dictionary) -> Dictionary:
	# Minimal deterministic payment picker: satisfy pips first, then generic from any available.
	var resources: Dictionary = player.get("resources", {})
	var available: Dictionary = {}
	for faction_id in GameState.FACTION_IDS:
		available[faction_id] = int(resources.get(faction_id, {}).get("available", 0))
	var payment: Dictionary = {}
	var pips: Dictionary = cost.get("pips", {})
	for faction_id in pips.keys():
		var req := int(pips[faction_id])
		if req <= 0:
			continue
		if available.get(str(faction_id), 0) < req:
			return {}
		payment[str(faction_id)] = int(payment.get(str(faction_id), 0)) + req
		available[str(faction_id)] = int(available.get(str(faction_id), 0)) - req
	var generic := int(cost.get("generic", 0))
	for faction_id in GameState.FACTION_IDS:
		if generic <= 0:
			break
		var take: int = mini(generic, int(available.get(faction_id, 0)))
		if take > 0:
			payment[faction_id] = int(payment.get(faction_id, 0)) + take
			available[faction_id] = int(available.get(faction_id, 0)) - take
			generic -= take
	if generic > 0:
		return {}
	# normalize zero entries out
	var cleaned: Dictionary = {}
	for k in payment.keys():
		if int(payment[k]) > 0:
			cleaned[str(k)] = int(payment[k])
	return cleaned
