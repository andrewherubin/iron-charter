class_name ProcessedEffects
extends RefCounted
## Effect execution for moving cards out of the Processing Zone (reclaim/move).

const MOVE_OPS := ["reclaim_processed", "move_from_processing"]
const PROCESSING_DESTINATIONS := ["hand", "graveyard", "battlefield", "deck_top"]


static func reclaim_processed(engine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var destination := str(effect.get("destination", "hand"))
	if not PROCESSING_DESTINATIONS.has(destination):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var count := int(effect.get("count", 1))
	if count < 0:
		return {"ok": false, "error": "INVALID_EFFECT"}
	if count == 0:
		return {"ok": true}
	var player: Dictionary = engine.state.get_player(actor)
	if player.is_empty():
		return {"ok": true}
	var faction_filter := str(effect.get("faction", ""))
	var zone: Array = player.get("zones", {}).get("processing_zone", [])
	var chosen: Array = []
	for idx in range(zone.size() - 1, -1, -1):
		if chosen.size() >= count:
			break
		var iid := int(zone[idx])
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty():
			continue
		if faction_filter != "" and ZoneRules.processed_faction_for_card(card) != faction_filter:
			continue
		chosen.append(iid)
	for raw_iid in chosen:
		_move_processed_card(engine, player, int(raw_iid), destination, actor, events)
	return {"ok": true}


static func move_processed_card(
	engine, owner_seat: int, instance_id: int, destination: String, actor: int, events: Array
) -> Dictionary:
	if not PROCESSING_DESTINATIONS.has(destination):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var owner: Dictionary = engine.state.get_player(owner_seat)
	if owner.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	if not _move_processed_card(engine, owner, instance_id, destination, actor, events):
		return {"ok": false, "error": "INVALID_TARGET"}
	return {"ok": true}


static func _move_processed_card(
	engine, owner: Dictionary, instance_id: int, destination: String, actor: int, events: Array
) -> bool:
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty():
		return false
	var faction := ZoneRules.processed_faction_for_card(card)
	if not engine._remove_from_zone(owner, "processing_zone", instance_id, events):
		return false
	if bool(card.get("is_token", false)) and destination != "battlefield":
		(
			engine
			. _append_event(
				events,
				"token_removed",
				actor,
				{"target_instance_id": instance_id, "card_id": str(card.get("card_id", ""))},
			)
		)
		engine.state.card_instances.erase(str(instance_id))
		return true
	if destination == "deck_top":
		var deck: Array = owner.get("zones", {}).get("deck", [])
		deck.insert(0, instance_id)
		card["zone"] = "deck"
	else:
		engine._add_to_zone(owner, destination, instance_id)
	card["processed_faction"] = ""
	card["damage"] = 0
	card["committed"] = false
	card.erase("pinned")
	if destination == "battlefield":
		card["face_up"] = true
		card["ready"] = true
		card["summoning_sick"] = true
	elif destination == "graveyard":
		card["face_up"] = true
		card["ready"] = false
		card["summoning_sick"] = false
	else:
		card["face_up"] = false
		card["ready"] = false
		card["summoning_sick"] = false
	(
		engine
		. _append_event(
			events,
			"card_reclaimed",
			actor,
			{
				"instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"owner_seat": int(owner.get("seat", -1)),
				"destination": destination,
				"resource_faction": faction,
			},
		)
	)
	return true
