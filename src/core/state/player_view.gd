class_name PlayerView
extends RefCounted
## Player view projection for Iron Charter (I-10).
## Same view serves AI and network clients; redacts hidden info.


static func build(engine_state: GameState, seat: int) -> Dictionary:
	var player := engine_state.get_player(seat)
	if player.is_empty():
		return {}
	var public_players: Array = []
	for other in engine_state.players:
		public_players.append(_project_player(engine_state, other, int(other["seat"]) == seat))
	return {
		"schema_version": engine_state.schema_version,
		"match_id": engine_state.match_id,
		"turn_number": engine_state.turn_number,
		"active_seat": engine_state.active_seat,
		"first_player_seat": engine_state.first_player_seat,
		"phase": engine_state.phase,
		"step": engine_state.step,
		"priority_seat": engine_state.priority_seat,
		"viewer_seat": seat,
		"game_over": engine_state.game_over,
		"is_draw": engine_state.is_draw,
		"winner_seat": engine_state.winner_seat,
		"pending_decision": _project_pending(engine_state, seat),
		"pending_decisions": _project_decisions(engine_state, seat),
		"you": _project_player(engine_state, player, true),
		"players": public_players,
		"rules_mode": engine_state.rules_mode,
	}


static func _project_pending(engine_state: GameState, seat: int) -> Dictionary:
	var pending: Dictionary = engine_state.pending_decision
	var projected: Dictionary = {}
	if not pending.is_empty():
		var pending_type := str(pending.get("type", ""))
		var owner_seat := int(pending.get("seat", -1))
		if owner_seat == seat or pending_type == "combat":
			# Owners see their decisions; combat decisions contain public data
			# except simultaneous block submissions, which stay hidden from other
			# seats until all defenders have submitted and the block set is revealed.
			if pending_type == "combat":
				projected = _project_combat_pending(pending, seat)
			else:
				projected = GameState.canonicalize(pending)
		elif pending_type == "trigger_order":
			# Opponents see that a trigger order is pending, not source identities.
			var raw_triggers = pending.get("triggers", [])
			var count := (raw_triggers as Array).size() if raw_triggers is Array else 0
			projected = {"type": "trigger_order", "seat": owner_seat, "count": count}
		else:
			# Operation/ability triggers and unknown/future types fail closed: expose
			# only type and controlling seat, never hidden Operation identities/effects.
			projected = {"type": pending_type, "seat": owner_seat}
	return projected


static func _project_combat_pending(pending: Dictionary, seat: int) -> Dictionary:
	var projected: Dictionary = GameState.canonicalize(pending)
	var raw_submissions = pending.get("block_submissions", null)
	if raw_submissions is Dictionary or raw_submissions is Array:
		var own_submissions: Dictionary = {}
		if raw_submissions is Dictionary and (raw_submissions as Dictionary).has(str(seat)):
			own_submissions[str(seat)] = GameState.canonicalize((raw_submissions as Dictionary)[str(seat)])
		projected["block_submissions"] = own_submissions
	return projected


static func _project_decisions(engine_state: GameState, seat: int) -> Array:
	var projected: Array = []
	for raw in engine_state.pending_decisions:
		if raw is Dictionary:
			projected.append(_project_decision(engine_state, raw, seat))
	return projected


static func _project_decision(engine_state: GameState, decision: Dictionary, seat: int) -> Dictionary:
	var owner_seat := int(decision.get("seat", -1))
	if owner_seat != seat:
		# Opponents see only a minimal marker: never option identities, prompts,
		# legal responses, source/context details, or hidden-zone information.
		return {
			"decision_id": int(decision.get("decision_id", 0)),
			"kind": str(decision.get("kind", "")),
			"seat": owner_seat,
		}
	var view: Dictionary = GameState.canonicalize(decision)
	view["legal_responses"] = DecisionManager.legal_responses_for_state(engine_state, decision)
	return view


static func _project_player(engine_state: GameState, player: Dictionary, reveal_private: bool) -> Dictionary:
	var zones: Dictionary = player.get("zones", {})
	var view_zones: Dictionary = {}
	for zone_name in GameState.ZONE_NAMES:
		var ids: Array = zones.get(zone_name, [])
		if zone_name == "hand":
			if reveal_private:
				view_zones[zone_name] = _project_instances(engine_state, ids, true)
			else:
				view_zones[zone_name] = {"count": ids.size()}
		elif zone_name == "deck":
			view_zones[zone_name] = {"count": ids.size()}
		elif zone_name == "operation_zone":
			view_zones[zone_name] = _project_operations(engine_state, ids, reveal_private)
		elif zone_name in ["battlefield", "processing_zone", "graveyard", "exile", "leader_zone"]:
			view_zones[zone_name] = _project_instances(engine_state, ids, true)
		else:
			view_zones[zone_name] = {"count": ids.size()}

	var zone_counts: Dictionary = {}
	for zone_name in GameState.ZONE_NAMES:
		var ids: Array = zones.get(zone_name, [])
		zone_counts[zone_name] = ids.size()

	var doctrine: Dictionary = {"id": str(player.get("doctrine", {}).get("id", ""))}
	var raw_doctrine_config = player.get("doctrine", {}).get("config", {})
	if raw_doctrine_config is Dictionary:
		var doctrine_config: Dictionary = raw_doctrine_config
		doctrine["has_activated_ability"] = ContentRuntime.doctrine_config_has_activated_ability(doctrine_config)
		var raw_abilities = doctrine_config.get("abilities", [])
		doctrine["abilities"] = GameState.canonicalize(raw_abilities if raw_abilities is Array else [])
		var doctrine_text := str(doctrine_config.get("text", ""))
		if doctrine_text != "":
			doctrine["text"] = doctrine_text
		if reveal_private:
			doctrine["effects"] = GameState.canonicalize(doctrine_config.get("effects", []))
	elif reveal_private:
		doctrine["effects"] = []

	var counters: Dictionary = DerivedState.get_player_counters(player)
	return {
		"seat": int(player.get("seat", -1)),
		"name": str(player.get("name", "")),
		"status": int(player.get("status", GameState.PlayerStatus.ELIMINATED)),
		"team": str(player.get("team", "")),
		"primary_faction": str(player.get("primary_faction", "")),
		"secondary_faction": str(player.get("secondary_faction", "")),
		"life": int(player.get("life", 0)),
		"shield": int(counters.get("shield", 0)),
		"debt": int(counters.get("debt", 0)),
		"ward": int(counters.get("ward", 0)),
		"command": int(counters.get("command", 0)),
		"leverage": int(counters.get("leverage", 0)),
		"counters": GameState.canonicalize(counters),
		"debt_projection": _debt_projection(engine_state, player),
		"resources": GameState.canonicalize(player.get("resources", {})),
		"zone_counts": zone_counts,
		"zones": view_zones,
		"turn": GameState.canonicalize(player.get("turn", {})),
		"leader": GameState.canonicalize(player.get("leader", {})),
		"doctrine": doctrine,
	}


static func _debt_projection(engine_state: GameState, player: Dictionary) -> Dictionary:
	var debt := DerivedState.get_player_counter(player, "debt")
	var seat := int(player.get("seat", -1))
	var projection := DebtHook.project_next_collection(engine_state, seat)
	var life := int(player.get("life", 0))
	projection["debt"] = debt
	projection["life_after"] = maxi(0, life - int(projection.get("life_loss", 0)))
	return GameState.canonicalize(projection)


static func _project_instances(engine_state: GameState, instance_ids: Array, reveal_identities: bool) -> Dictionary:
	var cards: Array = []
	for instance_id in instance_ids:
		cards.append(_project_instance(engine_state, int(instance_id), reveal_identities))
	return {"count": instance_ids.size(), "cards": cards}


static func _project_operations(engine_state: GameState, instance_ids: Array, reveal_identities: bool) -> Dictionary:
	var cards: Array = []
	for instance_id in instance_ids:
		if reveal_identities:
			cards.append(_project_instance(engine_state, int(instance_id), true))
		else:
			cards.append({"face_down": true})
	return {"count": instance_ids.size(), "cards": cards}


static func _project_instance(engine_state: GameState, instance_id: int, reveal_identity: bool) -> Dictionary:
	var key := str(instance_id)
	var card: Dictionary = engine_state.card_instances.get(key, {})
	if card.is_empty():
		return {"instance_id": instance_id, "known": false}
	if reveal_identity:
		return GameState.canonicalize(card)
	return {
		"instance_id": instance_id,
		"known": false,
		"controller_seat": int(card.get("controller_seat", -1)),
		"owner_seat": int(card.get("owner_seat", -1)),
		"zone": str(card.get("zone", "")),
	}
