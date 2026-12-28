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
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	card["is_token"] = true
	if token_id in ["citizen_token", "conscript_token"]:
		card["is_launch_token"] = true
	var raw_flags = config.get("capability_flags", null)
	if raw_flags is Array and not (raw_flags as Array).is_empty():
		var flags: Array = []
		for raw_flag in raw_flags:
			flags.append(str(raw_flag))
		card["capability_flags"] = flags
	engine._add_to_zone(player, "battlefield", instance_id)
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = true
	card["damage"] = 0
	DerivedState._ensure_card_maps(card)
	return instance_id
