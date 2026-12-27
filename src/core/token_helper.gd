class_name TokenHelper
extends RefCounted
## Deterministic battlefield token creation helper (used by engine and setup effects).


static func create_token(engine, seat: int, token_id: String) -> int:
	var raw_config = engine.token_defs.get(token_id, null)
	if not (raw_config is Dictionary):
		return -1
	var player: Dictionary = engine.state.get_player(seat)
	if player.is_empty():
		return -1
	var config: Dictionary = raw_config
	var instance_id: int = engine._create_card_instance(seat, config, "battlefield")
	player["zones"]["battlefield"].append(instance_id)
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = true
	card["damage"] = 0
	card["is_token"] = true
	return instance_id
