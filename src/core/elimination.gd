class_name Elimination
extends RefCounted
## Player elimination helpers (M2 minimal).

const GameStateScript = preload("res://src/core/state/game_state.gd")


static func eliminate_player(engine, seat: int, reason: String = "", events: Array = []) -> void:
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return
	if int(player.get("status", GameStateScript.PlayerStatus.ELIMINATED)) == GameStateScript.PlayerStatus.ELIMINATED:
		return
	player["status"] = GameStateScript.PlayerStatus.ELIMINATED
	for zone_name in GameStateScript.ZONE_NAMES:
		var zone: Array = player.get("zones", {}).get(zone_name, [])
		for iid in zone:
			var card: Dictionary = engine.state.card_instances.get(str(int(iid)), {})
			if not card.is_empty():
				card["zone"] = "eliminated"
				card["ready"] = false
				card["committed"] = false
		zone.clear()
	for resource_id in GameStateScript.RESOURCE_IDS:
		player["resources"][resource_id] = {"capacity": 0, "available": 0}
	# RESET-17A E-23 elimination cleanup: player counters/statuses and any
	# seat-owned pending decisions are discarded (Debt/Ward/Command/Leverage).
	if player.get("counters", null) is Dictionary:
		(player["counters"] as Dictionary).clear()
	if player.get("statuses", null) is Dictionary:
		(player["statuses"] as Dictionary).clear()
	player["debt"] = 0
	player["shield"] = 0
	if player.get("turn", null) is Dictionary:
		var turn: Dictionary = player["turn"]
		turn.erase("initiative_bonus")
		turn.erase("initiative_extra_draw_pending")
	if not (engine.state.pending_decisions as Array).is_empty():
		var kept_decisions: Array = []
		for raw_decision in engine.state.pending_decisions:
			if raw_decision is Dictionary and int((raw_decision as Dictionary).get("seat", -1)) != seat:
				kept_decisions.append(raw_decision)
		engine.state.pending_decisions = kept_decisions
	engine.state.resolution_frames = []
	if not engine.state.pending_decision.is_empty():
		var pending: Dictionary = engine.state.pending_decision
		var pending_seat := int(pending.get("seat", -1))
		var pending_attacker := int(pending.get("attacker_seat", -1))
		if pending_seat == seat or pending_attacker == seat:
			engine.state.pending_decision = {}
			engine.state.deferred_combat = {}
		elif pending.get("pending_defenders", null) is Array:
			var defenders: Array = pending.get("pending_defenders", [])
			var filtered: Array = []
			for d in defenders:
				if int(d) != seat:
					filtered.append(d)
			pending["pending_defenders"] = filtered
			var raw_submissions = pending.get("block_submissions", {})
			if raw_submissions is Dictionary:
				(raw_submissions as Dictionary).erase(str(seat))
			engine.state.pending_decision = pending
			if filtered.is_empty() and str(pending.get("step", "")) == "blocks":
				CombatActions._finalize_block_submissions(engine, pending, events)
	if not engine.state.deferred_combat.is_empty():
		var combat: Dictionary = engine.state.deferred_combat
		if int(combat.get("attacker_seat", -1)) == seat:
			engine.state.deferred_combat = {}
	var ldr: Dictionary = player.get("leader", {})
	player["leader"] = {"id": str(ldr.get("id", "")), "tax_generic": int(ldr.get("tax_generic", 0)), "instance_id": -1}
	player["doctrine"] = {"id": str(player.get("doctrine", {}).get("id", ""))}
	if reason != "":
		EventEmittersState.emit_player_eliminated(engine, events, seat, reason)
		engine._check_victory(events)
