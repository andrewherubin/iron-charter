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
	var ldr: Dictionary = player.get("leader", {})
	player["leader"] = {"id": str(ldr.get("id", "")), "tax_generic": int(ldr.get("tax_generic", 0)), "instance_id": -1}
	player["doctrine"] = {"id": str(player.get("doctrine", {}).get("id", ""))}
	if reason != "":
		engine._append_event(events, "player_eliminated", seat, {"seat": seat, "reason": reason})
		engine._check_victory(events)
